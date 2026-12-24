local ADDON = ADDON
local BEDS = marauth.beds

--- Keeps small entities' padded aim bounds from taking the aim while it rests inside a free bed, so Use lies down instead of picking up a pencil beside the crosshair. Anything actually under the crosshair still wins, as `GetAimedVolume` lets it.
---@realm shared
---@param client Player
---@return boolean|nil
function ADDON:ShouldPadAim(client)
    if ( BEDS:GetAimedBed(client) ) then return false end
end
