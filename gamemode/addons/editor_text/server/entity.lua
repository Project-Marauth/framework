--- The `editor_text` class. It is registered from this server file instead of the addon's `entities/` folder, because that loader also registers its classes on clients, and only the server may know this one. Addons load in `GM:Initialize`, which runs before the map's entities spawn.
---@class editor_text : ENT
local ENTITY = {
    Type = "point",
    Base = "base_point",
    PrintName = "Editor Text",
    Author = "riggs9162",
    Spawnable = false,
    DisableDuplicator = true,
}

--- Collects the label's keys, which arrive before `Initialize`.
---@realm server
---@param key string
---@param value string
function ENTITY:KeyValue(key, value)
    self.labelKeys = self.labelKeys or {}
    self.labelKeys[string.lower(key)] = value
end

--- Hands the label to the addon's list and removes the entity, so it keeps no edict.
---@realm server
function ENTITY:Initialize()
    marauth.editorText:AddLabel(self.labelKeys or {}, self:GetPos(), self:GetAngles())
    self:Remove()
end

scripted_ents.Register(ENTITY, "editor_text")
