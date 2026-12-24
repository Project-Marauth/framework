--- Following a player while observing, built without `Player:Spectate`.
---
--- The engine spectate modes take the player's body out of the world and hand the camera to the engine, which fights the concealment above and gives no room for a custom third-person rig. Instead the observer's own body is dragged along behind the target, which keeps positional audio and PVS correct for free, and the client draws the camera wherever it likes through `CalcView`.
---@realm server

local observer = marauth.admin.observer

--- Locks an observer onto a player. Re-targeting an already-following observer just moves the lock.
---@realm server
---@param client Player The observer.
---@param target Player Who to follow.
---@return boolean bSuccess
---@return string|nil reason
function observer:Spectate(client, target)
    if ( !self:IsObserving(client) ) then return false, "@admin.server.observer.notobserving" end
    if ( !marauth.util:IsValidPlayer(target) or !IsValid(target) ) then return false, "@admin.server.observer.notconnected" end
    if ( target == client ) then return false, "@admin.server.observer.self" end

    if ( !client:CanTarget(target) ) then return false, "@admin.server.observer.outranks" end

    client:SetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, target:SteamID64())

    client:CreateTimer("observer.follow", MARAUTH_OBSERVER_FOLLOW_INTERVAL, 0, function(observing)
        local following = observer:GetTarget(observing)
        if ( !IsValid(following) ) then
            observer:StopSpectating(observing)
            return
        end

        observing:SetPos(following:GetPos())
    end)

    client:SetPos(target:GetPos())

    hook.Run("OnObserverSpectateStarted", client, target)

    return true
end

--- Releases the lock and returns the observer to free flight where they were.
---@realm server
---@param client Player
function observer:StopSpectating(client)
    if ( !IsValid(client) ) then return end

    client:RemoveTimer("observer.follow")

    if ( client:GetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "") == "" ) then return end

    client:SetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "")

    hook.Run("OnObserverSpectateStopped", client)
end

--- Moves the lock to the next or previous connected player the observer is allowed to follow, wrapping at both ends.
---@realm server
---@param client Player
---@param direction number 1 for next, -1 for previous.
---@return boolean bSuccess
function observer:CycleSpectate(client, direction)
    if ( !self:IsObserving(client) ) then return false end

    local candidates = {}
    for _, target in player.Iterator() do
        if ( target == client or target:IsBot() ) then continue end

        if ( !client:CanTarget(target) ) then continue end

        candidates[#candidates + 1] = target
    end

    if ( #candidates == 0 ) then return false end

    table.sort(candidates, function(a, b)
        return a:SteamID64() < b:SteamID64()
    end)

    local current = self:GetTarget(client)
    local index = 0

    for i = 1, #candidates do
        if ( candidates[i] != current ) then continue end

        index = i
        break
    end

    local nextIndex = ( ( index - 1 + ( direction < 0 and -1 or 1 ) ) % #candidates ) + 1

    return self:Spectate(client, candidates[nextIndex])
end

hook.Add("ShouldCullTransmit", "marauth.admin.observer.transmit", function(client)
    if ( IsValid(marauth.admin.observer:GetTarget(client)) ) then return false end
end)

-- Belt and braces against the gap between body moves: the follow timer runs four times a second, so for up to a quarter second the observer's ears and PVS trail the target. Adding the target's origin keeps everything around them networked in the meantime. Guarded with `TestPVS` because adding an already-present PVS has a history of server crashes.
hook.Add("SetupPlayerVisibility", "marauth.admin.observer.visibility", function(client)
    local target = marauth.admin.observer:GetTarget(client)
    if ( !IsValid(target) ) then return end
    if ( target:TestPVS(client) ) then return end

    AddOriginToPVS(target:GetPos())
end)
