local INVENTORY = marauth.inventory.meta

--- Human-readable debug string, e.g. `Inventory[12 8x6]`.
---@realm shared
---@return string label The formatted inventory descriptor.
function INVENTORY:__tostring()
    return string.format("Inventory[%s %dx%d]", tostring(self.id or "unsaved"),
        tonumber(self.width) or 0, tonumber(self.height) or 0)
end

--- Returns the inventory's numeric DB id, or 0 when unsaved.
---@realm shared
---@return number id The inventory id.
function INVENTORY:GetID()
    return tonumber(self.id) or 0
end

--- Returns the backpack grid width in cells.
---@realm shared
---@return number width The grid width.
function INVENTORY:GetWidth()
    return tonumber(self.width) or MARAUTH_INVENTORY_DEFAULT_WIDTH
end

--- Returns the backpack grid height in cells.
---@realm shared
---@return number height The grid height.
function INVENTORY:GetHeight()
    return tonumber(self.height) or MARAUTH_INVENTORY_DEFAULT_HEIGHT
end

--- Reads an arbitrary value from the inventory's data bag, falling back to `default` when absent.
---@realm shared
---@param key any Data bag key.
---@param default any Value returned when the key is unset.
---@return any value The stored value, or `default`.
function INVENTORY:GetData(key, default)
    if ( !istable(self.data) ) then return default end

    local value = self.data[key]
    if ( value == nil ) then return default end

    return value
end

--- Writes a value into the inventory's data bag and flags the inventory for saving.
---@realm shared
---@param key any Data bag key.
---@param value any Value to store.
function INVENTORY:SetData(key, value)
    self.data = self.data or {}
    self.data[key] = value
    self.needsSaving = true
end

--- Builds the persistence-ready snapshot. Used by DB write paths and the server→client `inventory.sync` push. The items map keeps class denormalised on the wire so the client can render names / counts / tooltips without a per-item registry round trip. Persistence callers (`marauth.inventory:Save`) strip the class field to match the slim DB shape (`{rowID: {x, y}}`); class lives in `marauth_items.class`.
---@realm shared
---@return table snapshot A table with `id`, `width`, `height`, `items`, `data`.
function INVENTORY:GetSaveTable()
    return {
        id     = self.id,
        width  = self.width,
        height = self.height,
        items  = self.items,
        data   = self.data,
    }
end
