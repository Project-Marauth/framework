local ADDON = ADDON
local VOLUMES = marauth.lootVolumes

--- Puts the volume under the crosshair behind the use prompt, since the prompt's trace passes straight through it.
---@realm client
---@param client Player
---@return Entity|nil volume
function ADDON:GetAimedUseEntity(client)
    return VOLUMES:GetAimedVolume(client)
end
