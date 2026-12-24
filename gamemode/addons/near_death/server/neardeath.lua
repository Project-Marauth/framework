--- The near-death state machine. Owns every transition between upright, downed, stabilised, dead and respawned, and is the only thing that writes the `nearDeath.*` syncvars. Nothing here persists: the state is session-only by design, because a reconnecting player must never come back downed onto a body that no longer exists.
---@realm server

-- Players currently being finished off. `Expire` clears the downed state before it applies the killing damage, which would otherwise walk straight back into the interception hook and down them again.
marauth.nearDeath.finishing = marauth.nearDeath.finishing or {}

--- Returns the hitgroup of the trace attack currently in flight, or `HITGROUP_GENERIC` when there is no fresh stamp. `ScalePlayerDamage` runs from `TraceAttack`, one step ahead of `TakeDamage`, and never runs at all for fall, drowning, fire or the needs depletion ticks, so anything older than a tick is treated as no hitgroup at all.
---@realm server
---@param client Player Player being hit.
---@return number hitgroup
function marauth.nearDeath:GetRecentHitgroup(client)
    local bucket = client:GetTable().marauth
    if ( !istable(bucket) ) then return HITGROUP_GENERIC end
    if ( ( tonumber(bucket.nearDeathHitgroupAt) or 0 ) < CurTime() - engine.TickInterval() ) then return HITGROUP_GENERIC end

    return tonumber(bucket.nearDeathHitgroup) or HITGROUP_GENERIC
end

--- Records the hitgroup of the trace attack in flight so the lethality check can apply the headshot carve-out. Deliberately stores rather than mutates, so it does not matter whether this runs before or after the apparel mitigation listener.
---@realm server
---@param client Player Player being hit.
---@param hitgroup number HITGROUP_* the trace landed on.
function marauth.nearDeath:StampHitgroup(client, hitgroup)
    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    clientTable.marauth.nearDeathHitgroup = hitgroup
    clientTable.marauth.nearDeathHitgroupAt = CurTime()
end

--- True when this blow should kill outright rather than drop the player. Explosions and head trauma are decisive by default; a schema adds its own carve-outs through `IsDamageInstantlyLethal`.
---@realm server
---@param client Player Player taking the blow.
---@param dmginfo CTakeDamageInfo The damage.
---@return boolean bLethal
function marauth.nearDeath:IsInstantlyLethal(client, dmginfo)
    if ( MARAUTH_CONFIG_NEARDEATH_BLOCK_BLAST and dmginfo:IsDamageType(DMG_BLAST) ) then return true end
    if ( MARAUTH_CONFIG_NEARDEATH_BLOCK_HEADSHOT and self:GetRecentHitgroup(client) == HITGROUP_HEAD ) then return true end

    return hook.Run("IsDamageInstantlyLethal", client, dmginfo) == true
end

--- Arms (or re-arms) the bleedout clock. The deadline is replicated once and the countdown is derived client-side from it, so a two-minute bleedout costs one net message rather than a hundred and twenty.
---@realm server
---@param client Player Downed player.
---@param seconds number Seconds until expiry. Anything at or below zero expires immediately.
function marauth.nearDeath:ArmClock(client, seconds)
    client:RemoveTimer("nearDeath.bleedout")

    if ( seconds <= 0 ) then
        self:Expire(client)
        return
    end

    client:SetSyncVar("nearDeath.deadline", CurTime() + seconds)

    client:CreateTimer("nearDeath.bleedout", seconds, 1, function(player)
        marauth.nearDeath:Expire(player)
    end)
end

--- Puts a player into the downed state: spawns their body, pins their health, takes the player entity out of play and starts the bleedout clock. Returns false when no body could be spawned (a model that cannot ragdoll), in which case the caller must let the ordinary death run instead. Nothing is mutated before that check, so a false return leaves the player untouched.
---@realm server
---@param client Player Player going down.
---@param dmginfo? CTakeDamageInfo The blow that put them there.
---@return boolean bDowned
function marauth.nearDeath:Down(client, dmginfo)
    local body = self:AttachBody(client, dmginfo)
    if ( !IsValid(body) ) then return false end

    local entry = self:GetEntry(client)
    entry.medic = nil
    entry.attacker = ( dmginfo != nil ) and dmginfo:GetAttacker() or nil
    entry.inflictor = ( dmginfo != nil ) and dmginfo:GetInflictor() or nil

    entry.graceUntil = CurTime() + ( tonumber(MARAUTH_CONFIG_NEARDEATH_BODY_GRACE) or 0 )

    client:SetHealth(1)
    client:SetArmor(0)

    local seconds = tonumber(MARAUTH_CONFIG_NEARDEATH_BLEEDOUT) or 120

    client:SetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_DOWNED)
    client:SetSyncVar("nearDeath.remaining", 0)
    client:SetSyncVar("nearDeath.total", seconds)
    self:ArmClock(client, seconds)

    hook.Run("PlayerHurt", client, entry.attacker or game.GetWorld(), client:Health(), dmginfo and dmginfo:GetDamage() or 0)
    hook.Run("OnPlayerNearDeath", client, body, dmginfo, seconds)

    return true
end

--- Folds damage landing on a downed body into the bleedout clock rather than their health, which never moves again once they are down. A carve-out damage type or a single heavy hit finishes them; anything else costs seconds. A stabilised character who is shot is knocked back to unstable.
---@realm server
---@param client Player Downed player.
---@param dmginfo CTakeDamageInfo The damage.
---@return boolean bBlock Always true; the damage is swallowed.
function marauth.nearDeath:HandleDownedDamage(client, dmginfo)
    local damage = math.max(0, dmginfo:GetDamage())
    dmginfo:SetDamage(0)

    if ( damage <= 0 ) then return true end

    if ( self:IsInstantlyLethal(client, dmginfo) or damage >= MARAUTH_CONFIG_NEARDEATH_EXECUTE_DAMAGE ) then
        self:Expire(client, dmginfo)
        return true
    end

    if ( dmginfo:GetAttacker() == game.GetWorld() and dmginfo:IsDamageType(DMG_POISON) ) then
        damage = damage * ( tonumber(MARAUTH_CONFIG_NEARDEATH_NEEDS_MULTIPLIER) or 0 )
    end

    if ( damage <= 0 ) then return true end

    local entry = self:GetEntry(client)
    entry.attacker = dmginfo:GetAttacker()
    entry.inflictor = dmginfo:GetInflictor()

    local remaining = self:GetTimeRemaining(client) - ( damage * ( tonumber(MARAUTH_CONFIG_NEARDEATH_DAMAGE_PENALTY) or 0 ) )

    if ( self:IsStabilised(client) ) then
        self:Destabilise(client, remaining)
        return true
    end

    self:ArmClock(client, math.max(1, remaining))

    return true
end

--- Handles damage landing on a downed body. Once the grace window has passed, shooting a casualty finishes them: the body is the only thing left representing them in the world, and a bullet into it should mean exactly what it looks like. Physics and world damage are ignored outright, so being dragged through a doorway or dropped down a stairwell is not an execution.
---@realm server
---@param body Entity The downed body.
---@param dmginfo CTakeDamageInfo The damage.
---@return boolean bBlock Always true; the ragdoll's own health is meaningless here.
function marauth.nearDeath:HandleBodyDamage(body, dmginfo)
    dmginfo:SetDamage(0)

    local owner = self:GetBodyOwner(body)
    if ( !IsValid(owner) ) then return true end

    local attacker = dmginfo:GetAttacker()
    if ( !IsValid(attacker) ) then return true end
    if ( !attacker:IsPlayer() and !attacker:IsNPC() and !attacker:IsNextBot() ) then return true end

    local entry = self.downed[owner:SteamID64()]
    if ( istable(entry) and CurTime() < ( entry.graceUntil or 0 ) ) then return true end

    if ( hook.Run("CanPlayerExecuteCasualty", owner, attacker, dmginfo) == false ) then return true end

    self:Expire(owner, dmginfo)

    return true
end

--- Stabilises a downed character: the bleedout clock stops (or slows, with `MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY` above zero) and they stay on the floor until something raises them or `MARAUTH_CONFIG_NEARDEATH_STABILISED_RECOVERY` runs out and they come to on their own.
---@realm server
---@param client Player Downed player.
---@param medic? Player Player who treated them. Nil for a scripted stabilise.
---@param definition? table Item definition used, when there was one.
---@return boolean bStabilised False when the player was not in a state that can be stabilised.
function marauth.nearDeath:Stabilise(client, medic, definition)
    if ( !self:IsUnstable(client) ) then return false end

    local remaining = self:GetTimeRemaining(client)

    client:RemoveTimer("nearDeath.bleedout")
    client:SetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_STABILISED)
    client:SetSyncVar("nearDeath.remaining", remaining)

    local decay = tonumber(MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY) or 0
    if ( decay > 0 ) then
        self:ArmClock(client, remaining / decay)
    else
        self:ArmRecovery(client, tonumber(MARAUTH_CONFIG_NEARDEATH_STABILISED_RECOVERY) or 0)
    end

    hook.Run("OnPlayerStabilised", client, medic, definition, remaining)

    return true
end

--- Arms the clock that lets a stabilised character come to on their own. It shares the bleedout timer's name, so everything that already stops the bleedout (being raised, shot, killed, or disconnecting) stops this too. The deadline replicates; the frozen bleedout remainder in `nearDeath.remaining` is left alone for `Destabilise` to fall back on.
---@realm server
---@param client Player Stabilised player.
---@param seconds number Seconds until they recover. Zero or less leaves them down until somebody raises them.
function marauth.nearDeath:ArmRecovery(client, seconds)
    client:RemoveTimer("nearDeath.bleedout")

    if ( seconds <= 0 ) then
        client:SetSyncVar("nearDeath.deadline", 0)
        return
    end

    client:SetSyncVar("nearDeath.deadline", CurTime() + seconds)

    client:CreateTimer("nearDeath.bleedout", seconds, 1, function(player)
        marauth.nearDeath:Recover(player)
    end)
end

--- Stands a stabilised character back up once their recovery clock runs out. No space to stand in retries every half second, so a body shoved into a corner gets up as soon as it is moved; past `MARAUTH_CONFIG_NEARDEATH_RECOVERY_PATIENCE` they die rather than stay stuck on the floor.
---@realm server
---@param client Player Stabilised player.
function marauth.nearDeath:Recover(client)
    if ( !self:IsStabilised(client) ) then return end
    if ( self:Raise(client) ) then return end

    local deadline = tonumber(client:GetSyncVar("nearDeath.deadline", 0)) or 0
    if ( CurTime() >= deadline + ( tonumber(MARAUTH_CONFIG_NEARDEATH_RECOVERY_PATIENCE) or 0 ) ) then
        self:Expire(client)
        return
    end

    client:CreateTimer("nearDeath.bleedout", 0.5, 1, function(player)
        marauth.nearDeath:Recover(player)
    end)
end

--- Knocks a stabilised character back to unstable with the given clock remainder, because something hurt them while they lay there.
---@realm server
---@param client Player Stabilised player.
---@param seconds number Seconds to put back on the clock.
function marauth.nearDeath:Destabilise(client, seconds)
    client:SetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_DOWNED)
    client:SetSyncVar("nearDeath.remaining", 0)

    self:ArmClock(client, math.max(1, seconds))

    hook.Run("OnPlayerDestabilised", client)
end

--- Brings a downed character back onto their feet at `health`. The ragdoll service restores their physical state and saved weapons before medical state is cleared.
---@realm server
---@param client Player Downed player.
---@param medic? Player Player who treated them.
---@param definition? table Item definition used, when there was one.
---@param health? number Health to come back on. Defaults to `MARAUTH_CONFIG_NEARDEATH_REVIVE_HEALTH`.
---@return boolean bRaised False when the player was not down to begin with.
function marauth.nearDeath:Raise(client, medic, definition, health)
    if ( !self:IsDown(client) ) then return false end

    health = tonumber(health) or tonumber(MARAUTH_CONFIG_NEARDEATH_REVIVE_HEALTH) or 15

    self.raising = client
    local bRestored = marauth.ragdoll:Restore(client)
    self.raising = nil
    if ( !bRestored ) then return false end

    client:RemoveTimer("nearDeath.bleedout")
    client:SetHealth(math.Clamp(health, 1, client:GetMaxHealth()))
    client:SelectWeapon("marauth_hands")
    self:ResetState(client)
    self:ClearEntry(client)

    client:ForceSequence("getup_back")

    client:MarkInCombat()

    hook.Run("OnPlayerRevived", client, medic, definition, health)

    return true
end

--- Ends the near-death window in the only way that is not a rescue: the character really dies. The medical state is cleared while the body remains attached for the death service to convert in place; kill credit lands on whoever put them there. Fires `OnPlayerNearDeathExpired(client, attacker, bExecuted)` once they are dead, where `bExecuted` tells a finishing blow from a bleedout.
---@realm server
---@param client Player Downed player.
---@param dmginfo? CTakeDamageInfo The blow that finished them, when one did.
function marauth.nearDeath:Expire(client, dmginfo)
    if ( !self:IsDown(client) ) then return end

    if ( !client:Alive() ) then
        self:Clear(client, true)
        return
    end

    local steamID = client:SteamID64()
    local entry = self.downed[steamID]
    local attacker = istable(entry) and entry.attacker or nil
    local inflictor = istable(entry) and entry.inflictor or nil

    if ( dmginfo != nil ) then
        attacker = dmginfo:GetAttacker()
        inflictor = dmginfo:GetInflictor()
    end

    client:RemoveTimer("nearDeath.bleedout")
    self:ResetState(client)
    self:ClearEntry(client)

    self.finishing[steamID] = true

    if ( IsValid(attacker) and attacker != client ) then
        local killing = DamageInfo()
        killing:SetDamage(client:Health() + 1)
        killing:SetDamageType(( dmginfo != nil ) and dmginfo:GetDamageType() or DMG_GENERIC)
        killing:SetAttacker(attacker)
        killing:SetInflictor(IsValid(inflictor) and inflictor or attacker)

        client:TakeDamageInfo(killing)
    end

    if ( client:Alive() ) then
        client:Kill()
    end

    self.finishing[steamID] = nil

    hook.Run("OnPlayerNearDeathExpired", client, attacker, dmginfo != nil)
end

--- Starts the respawn wait shown as DECEASED. Called from the death hook, so it covers ordinary deaths as well as expired bleedouts.
---@realm server
---@param client Player Player that died.
function marauth.nearDeath:EnterDeceased(client)
    local seconds = math.max(0, tonumber(MARAUTH_CONFIG_NEARDEATH_DECEASED_WAIT) or 0)
    local deadline = CurTime() + seconds

    client:SetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_DECEASED)
    client:SetSyncVar("nearDeath.deadline", deadline)
    client:SetSyncVar("nearDeath.remaining", 0)
    client:SetSyncVar("nearDeath.total", seconds)

    hook.Run("OnPlayerDeceased", client, deadline)
end

--- Wipes the replicated state back to nothing. Syncvars are keyed by SteamID64 and survive both death and respawn, so leaving any of these set would follow the player into their next life.
---@realm server
---@param client Player Player to reset.
function marauth.nearDeath:ResetState(client)
    if ( self:GetState(client) == MARAUTH_NEARDEATH_STATE_NONE and ( tonumber(client:GetSyncVar("nearDeath.deadline", 0)) or 0 ) == 0 ) then return end

    client:SetSyncVar("nearDeath.state", MARAUTH_NEARDEATH_STATE_NONE)
    client:SetSyncVar("nearDeath.deadline", 0)
    client:SetSyncVar("nearDeath.remaining", 0)
    client:SetSyncVar("nearDeath.total", 0)
end

--- Tears down everything the addon owns for a player and puts their entity back the way it found it. Called on spawn (so an admin respawn on a downed player is a clean exit) and on map cleanup.
---@realm server
---@param client Player Player to clear.
---@param bKeepPosition? boolean Retained for compatibility; teardown always preserves the current position.
function marauth.nearDeath:Clear(client, bKeepPosition)
    self:StopBreathing(client)
    local entry = self.downed[client:SteamID64()]

    if ( !istable(entry) and self:GetState(client) == MARAUTH_NEARDEATH_STATE_NONE ) then return end

    client:RemoveTimer("nearDeath.bleedout")

    self:DetachBody(client)
    self:ResetState(client)
    self:ClearEntry(client)
end
