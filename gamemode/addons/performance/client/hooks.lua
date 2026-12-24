local ADDON = ADDON

--- Measures the frame rate, opens the offer when it is due and puts resting door shadows to sleep.
---@realm client
function ADDON:Think()
    marauth.performance:Think()
    marauth.performance:SweepDoors()
end

--- Restarts the measurement, after a warm-up, whenever the local player loads a character.
---@realm client
---@param client Player
function ADDON:OnCharacterLoaded(client)
    marauth.performance:OnCharacterLoaded(client)
end

--- Tracks doors as they reach the client so the sweep can put their physics shadows to sleep.
---@realm client
---@param entity Entity
function ADDON:OnEntityCreated(entity)
    marauth.performance:TrackDoor(entity)
end
