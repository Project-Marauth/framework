local ADDON = ADDON

--- Drops any styling request involving a leaving player, in both directions. A pending entry keyed by someone who has gone would otherwise sit until it expired, and a grant they gave would outlive them.
---@realm server
---@param client Player The disconnecting player.
function ADDON:PlayerDisconnected(client)
    if ( !IsValid(client) ) then return end

    marauth.barber:Clear(client)

    for steamID, entry in pairs(marauth.barber.pending) do
        if ( entry.actor == client ) then marauth.barber.pending[steamID] = nil end
    end

    if ( istable(marauth.barber.granted) ) then
        for steamID, entry in pairs(marauth.barber.granted) do
            if ( entry.actor == client ) then marauth.barber.granted[steamID] = nil end
        end
    end
end
