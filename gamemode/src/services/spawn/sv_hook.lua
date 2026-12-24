--- Server-side wiring for the spawn selection service: the listeners that decide when a picker is offered, the lockdown that protects a player while one is open, the timeout sweep, and an admin concommand for driving the flow without having to die.
---@realm server

-- How often expired selections are swept. Far tighter than the quiz service's sweep because a frozen player waiting on GC is a visible stall rather than a silent one.
local SPAWN_GC_INTERVAL = 1

-- ---------------------------------------------------------------------------
-- Offers
-- ---------------------------------------------------------------------------

hook.Add("OnCharacterLoaded", "marauth.spawn.offerOnLoad", function(client, character)
    marauth.spawn:OfferOnLoad(client, character)
end)

hook.Add("PlayerSpawn", "marauth.spawn.offerOnRespawn", function(client)
    timer.Simple(0, function()
        marauth.spawn:OfferOnRespawn(client)
    end)
end)

-- Players whose faction/class change is already queued for an offer this tick, so the two hooks `JoinFactionAndClass` fires produce one picker rather than two. Each entry holds the index of the faction the change took the player out of, when the faction changed.
local pendingRoleOffer = {}

--- Queues a role-change offer for the end of the tick. Deferred so a `CharacterFactionTransition` claimant and the loadout hooks have both had their say before the player is frozen, and coalesced because a combined faction-and-class transition fires two hooks for one decision.
---@realm server
---@param character table The character whose role changed.
---@param leftFaction? number Index of the faction the change took them out of, when the faction changed.
local function queueRoleOffer(character, leftFaction)
    if ( !istable(character) ) then return end

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()
    local pending = pendingRoleOffer[steamID64]

    if ( pending ) then
        pending.leftFaction = pending.leftFaction or leftFaction
        return
    end

    pending = { leftFaction = leftFaction }
    pendingRoleOffer[steamID64] = pending

    timer.Simple(0, function()
        pendingRoleOffer[steamID64] = nil

        marauth.spawn:OfferOnRoleChange(client, pending.leftFaction and marauth.faction:GetByIndex(pending.leftFaction) or nil)
    end)
end

hook.Add("OnCharacterFactionChanged", "marauth.spawn.offerOnRoleChange", function(character, _, previousIndex)
    queueRoleOffer(character, previousIndex)
end)

hook.Add("OnCharacterClassChanged", "marauth.spawn.offerOnRoleChange", function(character)
    queueRoleOffer(character)
end)

-- ---------------------------------------------------------------------------
-- Lockdown
-- ---------------------------------------------------------------------------

--- Blocks all damage while a spawn selection is open. Blanket rather than attacker-filtered: world triggers and fall damage are just as unfair to somebody who has been frozen and handed a menu.
---@realm server
---@param client Player Player about to take damage.
---@return boolean|nil bTakeDamage False while a picker is open, nil otherwise.
hook.Add("PlayerShouldTakeDamage", "marauth.spawn.invulnerable", function(client)
    if ( marauth.spawn:IsPending(client) ) then return false end
end)

--- Leaves transmit culling off while a picker previews zones the player is not standing in.
---@realm server
---@param client Player Player being culled.
---@return boolean|nil bCull False while a picker is open, nil otherwise.
hook.Add("ShouldCullTransmit", "marauth.spawn.transmit", function(client)
    if ( marauth.spawn:GetSession(client) ) then return false end
end)

--- Streams the world around every offered zone while a picker is open, the same trick the scenes addon uses for the menu camera. Without it the preview looks at geometry the server never sent and renders as an empty void rather than the posting the player is being asked to choose.
---@realm server
---@param client Player Player whose visibility is being set up.
hook.Add("SetupPlayerVisibility", "marauth.spawn.pvs", function(client)
    local session = marauth.spawn:GetSession(client)
    if ( !session or !istable(session.points) ) then return end

    for _, position in pairs(session.points) do
        AddOriginToPVS(position)
    end
end)

-- ---------------------------------------------------------------------------
-- Teardown
-- ---------------------------------------------------------------------------

hook.Add("PlayerDeath", "marauth.spawn.cancel", function(client)
    marauth.spawn:Cancel(client)
end)

-- A character being put down takes the zones the open picker was offering with it, and the respawn `Unload` performs would otherwise land on the position a still-pending session is holding. Runs on the pre-hook so the freeze is released while the player is still the one the session was opened for.
hook.Add("PreCharacterUnloaded", "marauth.spawn.cancel", function(client)
    if ( !IsValid(client) ) then return end

    marauth.spawn:Cancel(client)
    marauth.spawn.lastPick[client:SteamID64()] = nil
end)

hook.Add("PlayerDisconnected", "marauth.spawn.cancel", function(client)
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()

    marauth.spawn.pending[steamID64] = nil
    marauth.spawn.lastPick[steamID64] = nil
    marauth.spawn.loadOptions[steamID64] = nil
    marauth.spawn.skipNextOffer[steamID64] = nil
    marauth.spawn.frozen[steamID64] = nil
end)

timer.Create("marauth.spawn.gc", SPAWN_GC_INTERVAL, 0, function()
    if ( !marauth or !marauth.spawn ) then return end

    marauth.spawn:SweepExpired()
end)

-- ---------------------------------------------------------------------------
-- Admin concommand: marauth_spawn_open [target_steamid]
-- ---------------------------------------------------------------------------

--- Resolves a target player from a SteamID string, falling back to the caller when the argument is omitted.
---@realm server
---@param caller Player The command caller, used as the fallback target.
---@param steamArg string|nil A SteamID or SteamID64 string to resolve.
---@return Player|nil target The resolved player, the caller when no argument was given, or nil when not found.
local function resolveTarget(caller, steamArg)
    if ( !isstring(steamArg) or steamArg == "" ) then return caller end

    for _, client in player.Iterator() do
        if ( client:SteamID() == steamArg or client:SteamID64() == steamArg ) then
            return client
        end
    end

    return nil
end

concommand.Add("marauth_spawn_open", function(caller, _, args)
    if ( IsValid(caller) and !caller:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) ) then
        caller:ChatAddText("@spawn.command.noPermission")
        return
    end

    local target = resolveTarget(caller, args[1])
    if ( !IsValid(target) ) then
        local key = "spawn.command.targetMissing"
        if ( IsValid(caller) ) then caller:ChatAddText(marauth.language:Pack(key)) else print(marauth.language:Get(key)) end
        return
    end

    if ( !marauth.spawn:Open(target, MARAUTH_SPAWN_REASON_MANUAL) ) then
        local key = "spawn.command.noZones"
        if ( IsValid(caller) ) then caller:ChatAddText(marauth.language:Pack(key, target:Nick(), game.GetMap())) else print(marauth.language:Get(key, target:Nick(), game.GetMap())) end
    end
end)
