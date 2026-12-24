--- Net handlers for the observer's own controls: the detach key, the cycle keys, and clicking a player on the ESP.
---
--- Every one re-derives authority from the privilege rather than trusting that the client was only given the controls it was entitled to.
---@realm server

local observer = marauth.admin.observer

--- Whether a caller may drive an observer session at all. Both the privilege and the live state are required: a client that never entered observer mode has nothing to detach from, and one that lost the privilege mid-session should stop being able to steer.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canObserve(client)
    return marauth.util:IsValidPlayer(client) and client:HasPrivilege(MARAUTH_PRIV_OBSERVER) and observer:IsObserving(client)
end

net.Receive("marauth.observer.detach", function(len, client)
    if ( !canObserve(client) ) then return end

    observer:StopSpectating(client)
end)

net.Receive("marauth.observer.spectate", function(len, client)
    local steamID64 = net.ReadString()
    if ( !canObserve(client) ) then return end
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    local target = player.GetBySteamID64(steamID64)
    if ( !IsValid(target) ) then return end

    local bSuccess, reason = observer:Spectate(client, target)
    if ( bSuccess ) then return end

    client:Notify(isstring(reason) and reason or "@admin.server.observer.followfailed", MARAUTH_TYPE_ERROR)
end)

net.Receive("marauth.observer.cycle", function(len, client)
    local direction = net.ReadType()
    if ( !canObserve(client) ) then return end

    observer:CycleSpectate(client, tonumber(direction) or 1)
end)
