local ADDON = ADDON
local VOLUMES = marauth.lootVolumes

--- Keeps small entities' padded aim bounds from taking the aim while it rests inside a loot volume, so Use searches the cabinet instead of opening the menu of a pencil beside the crosshair. Anything actually under the crosshair still wins, as `GetAimedVolume` lets it.
---@realm shared
---@param client Player
---@return boolean|nil
function ADDON:ShouldPadAim(client)
    if ( VOLUMES:GetAimedVolume(client) ) then return false end
end
