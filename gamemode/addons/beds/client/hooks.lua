local ADDON = ADDON
local BEDS = marauth.beds

--- Puts the bed under the crosshair behind the use prompt, since the prompt's trace passes straight through it.
---@realm client
---@param client Player
---@return Entity|nil bed
function ADDON:GetAimedUseEntity(client)
    return BEDS:GetAimedBed(client)
end
