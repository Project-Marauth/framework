local ADDON = ADDON

--- Starts culling once the map's entities exist.
---@realm server
function ADDON:InitPostEntity()
    marauth.transmit:Start()
end

--- A hot reload lands after InitPostEntity has already run.
---@realm server
function ADDON:OnReloaded()
    marauth.transmit:Start()
end

--- Picks up the entities a map cleanup replaced.
---@realm server
function ADDON:PostCleanupMap()
    marauth.transmit:Refresh()
end

--- Measures a prop from where it is once the hands lift it, since it is about to leave the spot it was remembered at.
---@realm server
---@param hands Weapon
---@param client Player
---@param entity Entity
function ADDON:HandsCarryStarted(hands, client, entity)
    marauth.transmit:MarkMoved(entity)
end

--- Measures a prop from where it is once a physgun lifts it.
---@realm server
---@param client Player
---@param entity Entity
function ADDON:OnPhysgunPickup(client, entity)
    marauth.transmit:MarkMoved(entity)
end

--- Measures a prop from where it is once a gravity gun lifts it.
---@realm server
---@param client Player
---@param entity Entity
function ADDON:GravGunOnPickedUp(client, entity)
    marauth.transmit:MarkMoved(entity)
end

--- Measures a prop from where it is once the use key lifts it.
---@realm server
---@param client Player
---@param entity Entity
function ADDON:OnPlayerPhysicsPickup(client, entity)
    marauth.transmit:MarkMoved(entity)
end

--- Forgets a leaving player.
---@realm server
---@param client Player
function ADDON:PlayerDisconnected(client)
    marauth.transmit.hidden[client] = nil
end
