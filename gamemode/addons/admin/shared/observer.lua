---@class marauth.admin.observer
--- Observer mode: noclip, but concealed. Entering noclip with the observer privilege makes staff invisible, non-solid, silent and untransmitted to ordinary players, so a report can be investigated without announcing that it is being investigated.
---
--- Mirrors what Helix and NutScript settled on - the trigger is `PlayerNoClip` rather than a command - and goes further on concealment, which both of those leave visible on the scoreboard, audible on voice and fully networked.
---
--- Server state lives in `server/observer/observer.lua`; the follow camera is `client/observer/observer.lua` and `server/observer/spectate.lua`.
---@realm shared
marauth.admin = marauth.admin or {}
marauth.admin.observer = marauth.admin.observer or {}

-- Replicated so both realms can answer "is this player observing" without a round trip, and so `EntitySyncVarChanged` gives the client a free event when it flips. Keyed by SteamID64 by the sync service, which means they outlive a respawn and have to be cleared deliberately.
MARAUTH_OBSERVER_VAR_ACTIVE = "observer.active"
MARAUTH_OBSERVER_VAR_TARGET = "observer.target"

-- View modes for the follow camera.
MARAUTH_OBSERVER_VIEW_FIRST = 0
MARAUTH_OBSERVER_VIEW_THIRD = 1

-- How far behind and above a spectated player the third-person camera sits before the clearance trace pulls it in.
MARAUTH_OBSERVER_ORBIT_DISTANCE = 96
MARAUTH_OBSERVER_ORBIT_HEIGHT   = 16

-- How often the server drags an observing player's body to the target they are following. Matches the near-death body follow: often enough that positional audio and PVS stay right, rarely enough that it is not a per-tick teleport.
MARAUTH_OBSERVER_FOLLOW_INTERVAL = 0.25

-- ---------------------------------------------------------------------------
-- Options the server reads
-- ---------------------------------------------------------------------------
-- Registered shared, not client-side, and that is load-bearing: the `option.changed` handler looks the id up in `marauth.option.stored` on the *receiving* realm and silently drops anything it does not recognise. A client-only registration means the server never records the push, so `marauth.option:Get(client, ...)` returns the fallback forever and the toggle looks inert. The purely cosmetic options stay in `client/observer/observer.lua`, because nothing server-side asks about them.

marauth.option:Add("observer.enabled", "boolean", true, {
    networked = true,
    privilege = MARAUTH_PRIV_OBSERVER,
    category = "@admin.shared.category.observer",
    name = "@admin.shared.observer.enabled",
})

-- Off by default: noclipping somewhere and being yanked back the moment you drop out of it is the surprising behaviour, and staff who want it can say so.
marauth.option:Add("observer.teleportBack", "boolean", false, {
    networked = true,
    privilege = MARAUTH_PRIV_OBSERVER,
    category = "@admin.shared.category.observer",
    name = "@admin.shared.observer.teleport_back",
})

--- Whether a player is currently in observer mode.
---
--- Both halves are required, and the privilege half is the load-bearing one: the flag is a replicated syncvar, and a replicated value can go stale in ways the writer never sees. Observing implies being *allowed* to observe, so demanding both means a stale flag on someone who could never have set it - an ordinary player - can never be believed. That is a property of the question, not a workaround, and it also means a demotion stops being treated as an observer the instant it lands rather than whenever the cleanup gets there.
---@realm shared
---@param client Player
---@return boolean bObserving
function marauth.admin.observer:IsObserving(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_OBSERVER) ) then return false end

    return client:GetSyncVar(MARAUTH_OBSERVER_VAR_ACTIVE, false) == true
end

--- The raw concealment flag, without the privilege check `IsObserving` applies.
---
--- Cleanup paths must use this rather than `IsObserving`: a player who was concealed and has just been demoted no longer satisfies `IsObserving`, so asking that question would skip the very tidy-up their demotion is supposed to trigger and strand them invisible.
---@realm shared
---@param client Player
---@return boolean bFlagged
function marauth.admin.observer:IsFlagged(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return client:GetSyncVar(MARAUTH_OBSERVER_VAR_ACTIVE, false) == true
end

--- The player an observer is following, if any.
---@realm shared
---@param client Player
---@return Player|nil target
function marauth.admin.observer:GetTarget(client)
    if ( !self:IsObserving(client) ) then return nil end

    local steamID64 = client:GetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "")
    if ( !marauth.util:IsSteamID64(steamID64) ) then return nil end

    local target = player.GetBySteamID64(steamID64)

    return IsValid(target) and target or nil
end

--- Whether a player is allowed to see observers. This is the single rule behind both the transmit filter and the ESP's "observing" marker, so staff never disagree about who is visible to whom.
---@realm shared
---@param client Player
---@return boolean bAllowed
function marauth.admin.observer:CanSeeObservers(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return client:HasPrivilege(MARAUTH_PRIV_OBSERVER)
end
