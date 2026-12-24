---@class marauth.inventory
--- Per-character inventory container. A 2D grid that stores references to `marauth_items` rows by their numeric DB id. Stacking is a UI concern: multiple rows of the same class can share `(x, y)` and the renderer collapses them. Equipment and apparel slots live on the character now (`character.equipment` and `character.apparel`), not on the inventory. In-memory shape (`inventory.items` map): `{ [rowID] = { class = "test_can", x = 1, y = 1 }, ... }`. Class is denormalised into the items map for O(1) UI lookups; on save it's stripped (`marauth_items.class` is the source of truth) and restored on load via the join query in sv_inventory.lua.
marauth.inventory = marauth.inventory or {}
marauth.inventory.stored = marauth.inventory.stored or {}
marauth.inventory.meta = marauth.inventory.meta or {}
marauth.inventory.meta.__index = marauth.inventory.meta

--- Whether a player is alive, conscious and free enough to interact with inventories. Anyone the schema reports as restrained through `IsPlayerRestrained(client)` has their hands bound, so they can't reach their own bag, a container or anything on the ground either.
---@realm shared
---@param client Player Player attempting the interaction.
---@return boolean bCanInteract
---@return string|nil code Failure code when refused: `INCAPACITATED` or `RESTRAINED`.
function marauth.inventory:CanInteract(client)
    if ( !IsValid(client) or !client:IsPlayer() or !client:Alive() ) then return false, "INCAPACITATED" end
    if ( client.IsNearDeath and client:IsNearDeath() ) then return false, "INCAPACITATED" end
    if ( hook.Run("IsPlayerRestrained", client) == true ) then return false, "RESTRAINED" end

    return true
end

marauth.inventory.equipmentSlots = {
    [MARAUTH_EQUIPMENT_PRIMARY]   = true,
    [MARAUTH_EQUIPMENT_SECONDARY] = true,
    [MARAUTH_EQUIPMENT_TERTIARY]  = true,
    [MARAUTH_EQUIPMENT_ARMOR]     = true,
}

marauth.inventory.apparelSlots = {
    [MARAUTH_APPAREL_HEAD]  = true,
    [MARAUTH_APPAREL_FACE]  = true,
    [MARAUTH_APPAREL_EYES]  = true,
    [MARAUTH_APPAREL_TORSO] = true,
    [MARAUTH_APPAREL_HANDS] = true,
    [MARAUTH_APPAREL_LEGS]  = true,
    [MARAUTH_APPAREL_FEET]  = true,
}

--- Builds a fresh in-memory inventory. The returned object is NOT persisted; sv_inventory.lua's `Save` writes it to the database. `data` may carry a previous save table or DB row payload to seed it.
---@realm shared
---@param data? table Initial fields: id, width, height, items, data.
---@return Inventory inventory The newly constructed inventory object.
function marauth.inventory:Create(data)
    local inventory = setmetatable({}, self.meta)

    inventory.id     = data and tonumber(data.id) or nil
    inventory.width  = data and tonumber(data.width)  or MARAUTH_INVENTORY_DEFAULT_WIDTH
    inventory.height = data and tonumber(data.height) or MARAUTH_INVENTORY_DEFAULT_HEIGHT

    inventory.items = {}
    if ( istable(data and data.items) ) then
        for rowID, entry in pairs(data.items) do
            local id = tonumber(rowID)
            if ( id and istable(entry) and ( entry.class == nil or isstring(entry.class) ) ) then
                inventory.items[id] = {
                    class = tostring(entry.class or ""),
                    x     = tonumber(entry.x) or 1,
                    y     = tonumber(entry.y) or 1,
                    data  = istable(entry.data) and table.Copy(entry.data) or nil,
                }
            end
        end
    end

    inventory.data = {}
    if ( istable(data and data.data) ) then
        for key, value in pairs(data.data) do
            inventory.data[key] = value
        end
    end

    inventory.needsSaving = false

    return inventory
end

--- Re-attach the metatable to a deserialised inventory payload (e.g. from a network message or DB column).
---@realm shared
---@param data table The deserialised payload to seed the inventory from.
---@return Inventory|nil inventory The reconstructed inventory, or nil when `data` isn't a table.
function marauth.inventory:Deserialize(data)
    if ( !istable(data) ) then return nil end

    return self:Create(data)
end

--- Returns the table of all registered inventories keyed by inventory id.
---@realm shared
---@return table stored Map of `{[id] = Inventory}`.
function marauth.inventory:GetAll()
    return self.stored
end

--- Looks up a registered inventory by its numeric id.
---@realm shared
---@param id number Inventory id.
---@return Inventory|nil inventory The registered inventory, or nil when absent.
function marauth.inventory:Get(id)
    if ( !isnumber(id) ) then return nil end

    return self.stored[id]
end

--- Registers an inventory in the shared store, keyed by its id. No-op when the inventory or its id is invalid.
---@realm shared
---@param inventory Inventory The inventory to register.
function marauth.inventory:Register(inventory)
    if ( !istable(inventory) or !isnumber(inventory.id) ) then return end

    self.stored[inventory.id] = inventory
end

-- ---------------------------------------------------------------------------
-- Validators
-- ---------------------------------------------------------------------------

local INVENTORY = marauth.inventory.meta

--- True when a `(x, y, width, height)` footprint fits entirely inside the backpack bounds.
---@realm shared
---@param x number Anchor cell X.
---@param y number Anchor cell Y.
---@param width number Footprint width in cells.
---@param height number Footprint height in cells.
---@return boolean bValid True when the footprint is in bounds.
function INVENTORY:IsValidBackpackPosition(x, y, width, height)
    width  = tonumber(width)  or 1
    height = tonumber(height) or 1
    x = tonumber(x)
    y = tonumber(y)
    if ( !x or !y ) then return false end
    if ( x != math.floor(x) or y != math.floor(y) ) then return false end
    if ( x < 1 or y < 1 ) then return false end
    if ( x + width  - 1 > self:GetWidth()  ) then return false end
    if ( y + height - 1 > self:GetHeight() ) then return false end

    return true
end

--- True when `slotKey` is a real equipment slot. For the misc slot, `miscIndex` must be a valid column within the misc row.
---@realm shared
---@param slotKey string Equipment slot key (MARAUTH_EQUIPMENT_*).
---@param miscIndex? number Column index when slotKey is MARAUTH_EQUIPMENT_MISC.
---@return boolean bValid True when the slot (and index) is valid.
function INVENTORY:IsValidEquipmentSlot(slotKey, miscIndex)
    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        local n = tonumber(miscIndex)
        return n != nil and n >= 1 and n <= MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE
    end

    return marauth.inventory.equipmentSlots[slotKey] == true
end

--- True when `slotKey` is a real apparel slot (MARAUTH_APPAREL_*).
---@realm shared
---@param slotKey string Apparel slot key.
---@return boolean bValid True when the slot is valid.
function INVENTORY:IsValidApparelSlot(slotKey)
    return marauth.inventory.apparelSlots[slotKey] == true
end

-- ---------------------------------------------------------------------------
-- Read accessors
-- ---------------------------------------------------------------------------

--- Returns the items map entry plus the registry definition for a row id. Replaces the old `GetBackpackItem(instanceID)`. The entry contains `class`, `x`, `y`; the definition supplies `width`, `height`, `maxStack`, `OnUse`, etc.
---@realm shared
---@param rowID number marauth_items.id
---@return table|nil entry The items map entry (`class`, `x`, `y`), or nil when absent.
---@return table|nil definition The registry definition for the entry's class.
function INVENTORY:GetItem(rowID)
    rowID = tonumber(rowID)
    if ( !rowID ) then return nil end

    local entry = self.items[rowID]
    if ( !istable(entry) ) then return nil end

    return entry, marauth.item:Get(entry.class)
end

--- Convenience: footprint width for a row id (from registry, with `1` as the fallback if the class isn't registered).
---@realm shared
---@param rowID number marauth_items.id
---@return number width Footprint width in cells.
function INVENTORY:GetItemWidth(rowID)
    local _, definition = self:GetItem(rowID)
    if ( !istable(definition) ) then return 1 end

    return tonumber(definition.width) or 1
end

--- Convenience: footprint height for a row id (from registry, with `1` as the fallback if the class isn't registered).
---@realm shared
---@param rowID number marauth_items.id
---@return number height Footprint height in cells.
function INVENTORY:GetItemHeight(rowID)
    local _, definition = self:GetItem(rowID)
    if ( !istable(definition) ) then return 1 end

    return tonumber(definition.height) or 1
end

-- ---------------------------------------------------------------------------
-- Iterators
-- ---------------------------------------------------------------------------

--- Iterates every populated items entry as `(rowID, entry, definition)`. The third return is the registry definition for `entry.class` (may be nil if the schema dropped the class out from under us).
---@realm shared
---@return function iterator A stateful iterator yielding `(rowID, entry, definition)`.
function INVENTORY:Items_Iter()
    local items = self.items
    local rowID

    return function()
        while ( true ) do
            local nextID, entry = next(items, rowID)
            rowID = nextID
            if ( nextID == nil ) then return nil end

            if ( istable(entry) ) then
                return nextID, entry, marauth.item:Get(entry.class)
            end
        end
    end
end

--- Iterates items map entries whose class matches `class`.
---@realm shared
---@param class string The item class id, e.g. `test_can`.
---@return function iterator A stateful iterator yielding `(rowID, entry)`.
function INVENTORY:Iter_ByClass(class)
    if ( !isstring(class) ) then return function() return nil end end

    local items = self.items
    local rowID

    return function()
        while ( true ) do
            local nextID, entry = next(items, rowID)
            rowID = nextID
            if ( nextID == nil ) then return nil end

            if ( istable(entry) and entry.class == class ) then
                return nextID, entry
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Querying
-- ---------------------------------------------------------------------------
-- Backpack grid helpers (`IsBackpackRectFree`, `FindFirstEmptyPosition`, `CountEmptyTiles`, internal `_CountAtCell`) live in `sh_inventory_grid.lua`.

--- True when at least one item with the given class is in the backpack.
---@realm shared
---@param identifier string Item class id or registry identifier.
---@return boolean bContains True when a matching item exists.
function INVENTORY:ContainsItem(identifier)
    local definition = marauth.item:Get(identifier)
    if ( !definition ) then return false end

    for _, entry in pairs(self.items) do
        if ( istable(entry) and entry.class == definition.id ) then return true end
    end

    return false
end

--- True when the backpack or its active server-side owner's equipment or apparel contains an item flagged `canConfiscate`.
---@realm shared
---@return boolean bHas True when a confiscatable item is present.
function INVENTORY:HasConfiscatable()
    local owner = SERVER and self:GetOwner() or nil
    local character

    if ( IsValid(owner) ) then character = owner:GetCharacter() end

    for _, _, definition in self:Items_Iter() do
        if ( istable(definition) and definition.canConfiscate == true ) then
            return true
        end
    end

    if ( character and character:GetInventory() == self ) then
        for _, _, definition in character:IterEquipment() do
            if ( istable(definition) and definition.canConfiscate == true ) then
                return true
            end
        end

        for _, definition in character:IterApparel() do
            if ( istable(definition) and definition.canConfiscate == true ) then
                return true
            end
        end
    end

    return false
end

--- Counts rows of `identifier` in the backpack. With the new model each row is one logical item, so the row count is the count.
---@realm shared
---@param identifier string Item class id or registry identifier.
---@return number count Number of matching rows.
function INVENTORY:CountItem(identifier)
    local definition = marauth.item:Get(identifier)
    if ( !definition ) then return 0 end

    local total = 0
    for _, entry in self:Items_Iter() do
        if ( istable(entry) and entry.class == definition.id ) then
            total = total + 1
        end
    end

    return total
end

--- Pre-flight room check before inserting `amount` of `identifier`. Returns true iff there's enough free / stackable space.
---@realm shared
---@param identifier string Item class id or registry identifier.
---@param amount? number Number of items to insert (defaults to 1).
---@return boolean bHasSpace True when there's room for the insert.
function INVENTORY:HasSpaceForItem(identifier, amount)
    amount = tonumber(amount) or 1
    if ( amount < 1 ) then return true end

    local definition = marauth.item:Get(identifier)
    if ( !definition ) then return false end

    local maxStack = tonumber(definition.maxStack) or 1
    local needed   = amount

    if ( maxStack != 1 ) then
        local visited = {}

        for _, entry in self:Iter_ByClass(definition.id) do
            if ( maxStack == 0 ) then return true end

            local cell = entry.x * 1000 + entry.y
            if ( visited[cell] ) then continue end

            visited[cell] = true

            local existing = self:_CountAtCell(definition.id, entry.x, entry.y)
            local fillable = math.max(0, maxStack - existing)
            needed = needed - fillable
            if ( needed <= 0 ) then return true end
        end
    end

    local perCell = (maxStack == 0) and needed or math.max(1, maxStack)
    local cellsNeeded = math.ceil(needed / perCell)

    local footprint = (tonumber(definition.width) or 1) * (tonumber(definition.height) or 1)
    if ( footprint < 1 ) then footprint = 1 end

    return self:CountEmptyTiles() >= cellsNeeded * footprint
end
