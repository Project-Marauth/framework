ENT.Type            = "anim"
ENT.Base            = "base_gmodentity"
ENT.PrintName       = "#marauth.ent.marauth_base_item.name"
ENT.Category        = "Marauth"
ENT.Spawnable       = false
ENT.AdminOnly       = true

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_base_item.name", "entities.marauth_base_item.name")
end

--- Disables collision between world item entities while leaving other collision pairs to their normal rules.
---@realm shared
---@param first Entity First entity in the collision pair.
---@param second Entity Second entity in the collision pair.
---@return boolean|nil bCollide False for two world items, otherwise no override.
local function shouldItemsCollide(first, second)
    if ( first:GetClass() == "marauth_base_item" and second:GetClass() == "marauth_base_item" ) then
        return false
    end
end

hook.Add("ShouldCollide", "marauth.item.world.collision", shouldItemsCollide)

--- The class id (e.g. "test_can") this world drop carries.
---@realm shared
---@return string The item registry class id.
function ENT:GetClass2()
    return tostring(self:GetSyncVar("class", ""))
end

--- The first marauth_items.id this drop carries, or 0 for a legacy drop without a cached row.
---@realm shared
---@return number The marauth_items row id, or 0 when absent.
function ENT:GetRowID()
    return tonumber(self:GetSyncVar("rowID", 0)) or 0
end

--- The number of item instances carried by this world drop.
---@realm shared
---@return number count Stack quantity, defaulting to one for legacy drops.
function ENT:GetCount()
    return tonumber(self:GetSyncVar("count", 1)) or 1
end

--- Per-instance extras (mirror of marauth_items.data). The server reads the whole mirror; clients only ever receive its public part (condition and the item's `networkedData` keys). Returns nil when absent so callers can pass it straight back into `INVENTORY:AddItem`.
---@realm shared
---@return table|nil The per-instance extras table, or nil when absent.
function ENT:GetExtras()
    if ( SERVER and self.itemExtras ) then return self.itemExtras end

    local value = self:GetSyncVar("extra", nil)
    return istable(value) and value or nil
end

--- Resolves the registered definition for this drop's class.
---@realm shared
---@return table|nil The registered item definition, or nil when the class is unknown.
function ENT:GetItemDefinition()
    return marauth.item:Get(self:GetClass2())
end

--- Display label used by the world prompt + dev overlays.
---@realm shared
---@return string The human-readable display name for this drop.
function ENT:GetDisplayName()
    local definition = self:GetItemDefinition()
    if ( !istable(definition) ) then return marauth.language:Get("entities.item.unknown") end

    local name = isfunction(definition.GetName) and definition:GetName({ data = self:GetExtras() }) or tostring(definition.name or definition.id)
    local count = self:GetCount()
    if ( count > 1 ) then return marauth.language:Get("entities.item.stack", name, count) end

    return marauth.language:Translate(name)
end
