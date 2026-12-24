local ADDON = ADDON
local SOURCES = marauth.waterSources

--- Keeps small entities' padded aim bounds from taking the aim while it rests inside a water source, so Use drinks instead of picking up a cup beside the crosshair. Anything actually under the crosshair still wins, as `GetAimedVolume` lets it.
---@realm shared
---@param client Player
---@return boolean|nil
function ADDON:ShouldPadAim(client)
    if ( SOURCES:GetAimedSource(client) ) then return false end
end
