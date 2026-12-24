--- Critical-incapacitation subsystem. A lethal blow drops the character onto a ragdoll body with a bleedout clock instead of killing them; medical equipment stabilises and then raises them, and letting the clock expire runs the ordinary death path. Everything a client needs rides four syncvars on the player, so the shared reads below answer on either realm the moment the state changes.
---@class marauth.nearDeath
---@field downed table Server-side records keyed by SteamID64: the medic claim, attacker attribution, and the frozen remainder.
marauth.nearDeath = marauth.nearDeath or {}
marauth.nearDeath.downed = marauth.nearDeath.downed or {}

--- Returns the player's current near-death state as one of the `MARAUTH_NEARDEATH_STATE_*` constants.
---@realm shared
---@param client Player|nil Player to read.
---@return number state
function marauth.nearDeath:GetState(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return MARAUTH_NEARDEATH_STATE_NONE end

    return tonumber(client:GetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_NONE)) or MARAUTH_NEARDEATH_STATE_NONE
end

--- Identifies living ragdoll attachments outside medical states for the unconscious camera and screen.
---@realm shared
---@param client Player|nil
---@return boolean
function marauth.nearDeath:IsUnconscious(client)
    return IsValid(client) and client:IsPlayer() and client:Alive()
        and self:GetState(client) == MARAUTH_NEARDEATH_STATE_NONE and marauth.ragdoll:IsRagdolled(client)
end

--- True while the player is on the floor, whether or not they have been stabilised. This is the "can still be saved" test every caller wants.
---@realm shared
---@param client Player|nil Player to test.
---@return boolean bDown
function marauth.nearDeath:IsDown(client)
    local state = self:GetState(client)

    return state == MARAUTH_NEARDEATH_STATE_DOWNED or state == MARAUTH_NEARDEATH_STATE_STABILISED
end

--- True while the player is on the floor with the bleedout clock still running.
---@realm shared
---@param client Player|nil Player to test.
---@return boolean bUnstable
function marauth.nearDeath:IsUnstable(client)
    return self:GetState(client) == MARAUTH_NEARDEATH_STATE_DOWNED
end

--- True while the player has been stabilised but not yet raised.
---@realm shared
---@param client Player|nil Player to test.
---@return boolean bStabilised
function marauth.nearDeath:IsStabilised(client)
    return self:GetState(client) == MARAUTH_NEARDEATH_STATE_STABILISED
end

--- True while the player is genuinely dead and serving the respawn wait.
---@realm shared
---@param client Player|nil Player to test.
---@return boolean bDeceased
function marauth.nearDeath:IsDeceased(client)
    return self:GetState(client) == MARAUTH_NEARDEATH_STATE_DECEASED
end

--- Returns the player's downed body, or nil when they have none. The syncvar carries the entity *index* rather than the entity, and it is resolved here on every read: the body is created and replicated in the same tick, so a client that decodes the message before the ragdoll exists on its end would otherwise cache a permanent NULL and never see the body at all.
---@realm shared
---@param client Player|nil Player to read.
---@return Entity|nil body
function marauth.nearDeath:GetBody(client)
    local body = marauth.ragdoll:GetBody(client)
    if ( !IsValid(body) or body:GetSyncVar("ragdoll.nearDeath", false) != true ) then return nil end

    return body
end

--- Resolves the casualty lying on a body, or nil when the entity is not a downed body (an ordinary corpse, a prop, a player). Both markers it reads travel on the entity rather than the player, so this answers on either realm and keeps answering while the owner is out of PVS.
---@realm shared
---@param entity Entity|nil Entity to test.
---@return Player|nil client
function marauth.nearDeath:GetBodyOwner(entity)
    if ( !IsValid(entity) ) then return nil end
    if ( entity:GetSyncVar("ragdoll.nearDeath", false) != true ) then return nil end

    local owner = marauth.util:GetPlayerBySteamID64(entity:GetSyncVar("ragdoll.owner", ""))
    if ( !IsValid(owner) or !self:IsDown(owner) or marauth.ragdoll:GetBody(owner) != entity ) then return nil end

    return owner
end

--- Seconds left on the clock, derived locally from the replicated deadline so the countdown costs no per-second networking. A stabilised character reads back their frozen remainder instead.
---@realm shared
---@param client Player|nil Player to read.
---@return number seconds
function marauth.nearDeath:GetTimeRemaining(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return 0 end

    if ( self:IsStabilised(client) and MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY <= 0 ) then
        return math.max(0, tonumber(client:GetSyncVar("nearDeath.remaining", 0)) or 0)
    end

    local deadline = tonumber(client:GetSyncVar("nearDeath.deadline", 0)) or 0

    return math.max(0, deadline - CurTime())
end

--- Seconds until a stabilised character comes to on their own, or nil when no recovery is coming: they are not stabilised, the schema turned recovery off, or their clock is decaying towards death instead.
---@realm shared
---@param client Player|nil Player to read.
---@return number|nil seconds
function marauth.nearDeath:GetRecoveryRemaining(client)
    if ( !self:IsStabilised(client) or MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY > 0 ) then return nil end

    local deadline = tonumber(client:GetSyncVar("nearDeath.deadline", 0)) or 0
    if ( deadline <= 0 ) then return nil end

    return math.max(0, deadline - CurTime())
end

--- Seconds the player's current countdown started from, for anything drawing a progress ring.
---@realm shared
---@param client Player|nil Player to read.
---@return number seconds
function marauth.nearDeath:GetTimeTotal(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return 0 end

    return math.max(0, tonumber(client:GetSyncVar("nearDeath.total", 0)) or 0)
end

--- Formats a countdown the way the overlay shows it. The wording, including the unpluralised "1 seconds", is deliberate: it matches the reference screens the system was built against. Schemas wanting different copy replace this function wholesale.
---@realm shared
---@param seconds number Seconds remaining.
---@return string text
function marauth.nearDeath:FormatRemaining(seconds)
    seconds = math.max(0, math.ceil(tonumber(seconds) or 0))

    local minutes = math.floor(seconds / 60)
    local rest = seconds % 60

    if ( minutes > 0 ) then
        return marauth.language:Get("neardeath.countdown.minutes", minutes, rest)
    end

    if ( rest <= 1 ) then
        return marauth.language:Get("neardeath.countdown.second", rest)
    elseif ( rest < 1 ) then
        return marauth.language:Get("neardeath.countdown.subsecond")
    end

    return marauth.language:Get("neardeath.countdown.seconds", rest)
end

--- Returns the shared ragdoll camera anchor.
---@realm shared
---@param body Entity
---@return Vector
function marauth.nearDeath:GetBodyEyePos(body)
    return marauth.ragdoll:GetBodyEyePos(body)
end
