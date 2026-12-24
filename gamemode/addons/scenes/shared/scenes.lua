---@class marauth.scenes
--- Registry of per-map scene definitions.
---@field stored table<string, table> Scene tables keyed by map name.
marauth.scenes = marauth.scenes or {}
marauth.scenes.stored = marauth.scenes.stored or {}

--- Registers the scene table for a given map.
---@realm shared
---@param map string Map name to associate the scenes with.
---@param scenes table Table of scene definitions for the map.
function marauth.scenes:AddMapScene(map, scenes)
    self.stored[map] = scenes
end

--- Returns the scene table registered for a given map.
---@realm shared
---@param map string Map name to look up.
---@return table|nil Scene table for the map, or nil if none is registered.
function marauth.scenes:GetMapScene(map)
    return self.stored[map]
end

--- Returns the scene table for the currently loaded map.
---@realm shared
---@return table|nil Scene table for the active map, or nil if none is registered.
function marauth.scenes:GetActiveScene()
    return self:GetMapScene(game.GetMap())
end
