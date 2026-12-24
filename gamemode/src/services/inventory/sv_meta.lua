--- Server-only inventory metatable methods. The complete server-side INVENTORY API surface lives here: ownership / networking helpers, the change-tracking entry point, the mutator suite (Insert/Take/Move/Equip/Wear/...), and the swap logic that bridges inventory.items ↔ character.equipment / .apparel.
---
--- Persistence (Save / Restore in core, plus CHARACTER:Create/LoadInventory), the change-debounced sync hooks, and the `marauth.item.row` master-table cache live in `core/sv_inventory.lua`.
---@realm server

local INVENTORY = marauth.inventory.meta

-- ---------------------------------------------------------------------------
-- Ownership / networking
-- ---------------------------------------------------------------------------

--- Resolves the player whose character currently owns this inventory. Walks loaded players and matches by `character.inventory == self`. The live instance lives at `character.inventory`; the numeric DB FK lives at `character.invID`.
---@realm server
---@return Player|nil owner The owning player, or nil when no online player owns this inventory.
function INVENTORY:GetOwner()
    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( istable(character) and character.inventory == self ) then
            return client
        end
    end

    return nil
end

-- Size in bytes past which an inventory message is closed and the remaining rows continue in the next one. Stock net drops anything over 64 KB, so a page ends well short of that.
local PAGE_BYTES = 40000

-- How many rows are written between two looks at the page size.
local PAGE_STRIDE = 16

-- Collects one row's display metadata: the fields its item lists in `networkedData`, plus `bIssued`. Returns nil when the row has none.
local function collectRowData(class, row)
    if ( !row ) then return nil end

    local data
    local definition = marauth.item:Get(class)
    local networked = definition and definition.networkedData

    if ( networked ) then
        for key in pairs(networked) do
            local value = row.data[key]
            if ( isstring(value) and #value <= 256 or isbool(value) or isnumber(value) and value == value and math.abs(value) < math.huge ) then
                data = data or {}
                data[key] = value
            end
        end
    end

    if ( row.data.bIssued == true ) then
        data = data or {}
        data.bIssued = true
    end

    return data
end

-- Adds one row to the set a client should hold. Grid rows pass their position; equipped and worn rows have none. Ids that resolve to no class are skipped.
local function collectRow(rows, rowID, class, x, y)
    rowID = tonumber(rowID)
    if ( !rowID or rowID == 0 ) then return end

    local row = marauth.item.row:Get(rowID)
    class = class or ( row and row.class )
    if ( !isstring(class) ) then return end

    rows[rowID] = {
        class = class,
        x = x,
        y = y,
        data = x and collectRowData(class, row) or nil,
        durability = row and marauth.durability:IsEnabled() and tonumber(row.data[MARAUTH_DATA_DURABILITY]) or nil,
    }
end

-- Whether two rows read the same on the client. Row metadata is flat, so one level of comparison covers it.
local function isSameRow(a, b)
    if ( a == nil or a.class != b.class or a.x != b.x or a.y != b.y or a.durability != b.durability ) then return false end
    if ( a.data == nil and b.data == nil ) then return true end
    if ( a.data == nil or b.data == nil ) then return false end

    for key, value in pairs(a.data) do
        if ( b.data[key] != value ) then return false end
    end

    for key in pairs(b.data) do
        if ( a.data[key] == nil ) then return false end
    end

    return true
end

--- Sends one client what changed in this inventory since `mirror` was last sent, as typed rows. Used for a player's own inventory (`inventory.sync`) and for open containers (`storage.sync`); `marauth.inventory:ReadChanges` is the other end.
---
--- Every row the client has to draw is included: grid rows with their position, and equipped and worn rows without one, since the slot maps only hold row ids. Each distinct class is written once per message and referred to by index afterwards. The slot maps and the inventory's own fields travel only when they changed. A large inventory continues over several messages, the last of which is marked, and each message carries a revision so a client that lost track can ask for a full copy.
---@realm server
---@param client Player The recipient.
---@param name string Network string to send on.
---@param mirror table What the client holds: `{ revision, rows, header }`. Updated in place.
---@param equipment table Map of equipment slot to row id, or to a list of row ids.
---@param apparel table Map of apparel slot to row id.
---@param bFull? boolean Send everything and have the client start over.
function INVENTORY:SendChanges(client, name, mirror, equipment, apparel, bFull)
    if ( bFull ) then
        mirror.rows = {}
        mirror.header = nil
    end

    local rows = {}

    for _, value in pairs(equipment) do
        if ( istable(value) ) then
            for _, rowID in pairs(value) do
                collectRow(rows, rowID)
            end
        else
            collectRow(rows, value)
        end
    end

    for _, rowID in pairs(apparel) do
        collectRow(rows, rowID)
    end

    for rowID, entry in pairs(self.items or {}) do
        collectRow(rows, rowID, entry.class, entry.x, entry.y)
    end

    local changed = {}
    local removed = {}

    for rowID, row in pairs(rows) do
        if ( !isSameRow(mirror.rows[rowID], row) ) then
            changed[#changed + 1] = rowID
        end
    end

    for rowID in pairs(mirror.rows) do
        if ( !rows[rowID] ) then
            removed[#removed + 1] = rowID
        end
    end

    local header = util.TableToJSON({ self.width, self.height, self.data or {}, equipment, apparel })
    local bHeader = header != mirror.header

    if ( !bFull and !bHeader and changed[1] == nil and removed[1] == nil ) then return end

    mirror.rows = rows
    mirror.header = header

    local count = #changed
    local cursor = 1

    repeat
        local classes = {}
        local classCount = 0

        mirror.revision = ( mirror.revision + 1 ) % 65536

        net.Start(name)
            net.WriteBool(bFull == true)
            net.WriteUInt(mirror.revision, 16)
            net.WriteInt(tonumber(self.id) or 0, 32)

            net.WriteBool(bHeader)
            if ( bHeader ) then
                net.WriteUInt(self:GetWidth(), 16)
                net.WriteUInt(self:GetHeight(), 16)
                net.WriteTable(self.data or {})
                net.WriteTable(equipment)
                net.WriteTable(apparel)
            end

            net.WriteUInt(#removed, 16)
            for i = 1, #removed do
                net.WriteInt(removed[i], 32)
            end

            while ( cursor <= count and ( cursor % PAGE_STRIDE != 0 or net.BytesWritten() < PAGE_BYTES ) ) do
                local rowID = changed[cursor]
                local row = rows[rowID]
                local class = classes[row.class]

                net.WriteBool(true)
                net.WriteInt(rowID, 32)

                if ( class ) then
                    net.WriteUInt(class, 12)
                else
                    classCount = classCount + 1
                    classes[row.class] = classCount

                    net.WriteUInt(0, 12)
                    net.WriteString(row.class)
                end

                net.WriteBool(row.x != nil)
                if ( row.x ) then
                    net.WriteUInt(row.x, 16)
                    net.WriteUInt(row.y, 16)
                end

                net.WriteBool(row.durability != nil)
                if ( row.durability ) then
                    net.WriteDouble(row.durability)
                end

                net.WriteBool(row.data != nil)
                if ( row.data ) then
                    net.WriteTable(row.data)
                end

                cursor = cursor + 1
            end

            net.WriteBool(false)
            net.WriteBool(cursor > count)
        net.Send(client)

        bFull = false
        bHeader = false
        removed = {}
    until ( cursor > count )
end

--- Sends this inventory to the player carrying it. The server remembers what each client was last sent, so only differences travel; `bFull`, a new inventory or a new character sends everything.
---@realm server
---@param client Player The recipient.
---@param bFull? boolean Send everything instead of only what changed.
function INVENTORY:Sync(client, bFull)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    local character = client:GetCharacter()
    character = istable(character) and character or nil

    local mirror = clientTable.marauth.inventoryMirror
    if ( !mirror or mirror.inventory != self or mirror.character != character ) then
        mirror = { inventory = self, character = character, revision = mirror and mirror.revision or 0 }
        clientTable.marauth.inventoryMirror = mirror
        bFull = true
    end

    self:SendChanges(client, "marauth.inventory.sync", mirror, character and character.equipment or {}, character and character.apparel or {}, bFull)
end

--- Pushes the whole inventory plus the owner's equipment and apparel maps to a single client, whatever it was sent before.
---@realm server
---@param client Player The recipient of the full inventory.
function INVENTORY:NetworkToClient(client)
    self:Sync(client, true)
end

--- Pushes what changed since the last sync to the inventory's owner, if one is currently online.
---@realm server
function INVENTORY:NetworkToOwner()
    local owner = self:GetOwner()
    if ( !IsValid(owner) ) then return end

    self:Sync(owner)
end

-- ---------------------------------------------------------------------------
-- Change tracking
-- ---------------------------------------------------------------------------

--- Marks the inventory dirty and fires `OnInventoryChanged`, which the debounced sync / save listeners pick up. Every mutator calls this after a successful change.
---@realm server
function INVENTORY:InventoryChanged()
    self.needsSaving = true
    hook.Run("OnInventoryChanged", self)
end

-- ---------------------------------------------------------------------------
-- Internal items-map manipulators
-- ---------------------------------------------------------------------------

-- Adds an entry to the items map. The row must already exist in the item.row cache (caller is expected to have inserted it there first). Also writes the back-link `marauth_items.invID = self.id` so the recovery sweep in Restore can find this row even if the items JSON column goes stale.
function INVENTORY:_AttachItem(rowID, class, x, y)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    if ( !rowID or !isstring(class) ) then return false end

    local row = marauth.item.row:Get(rowID)
    if ( !row or row.class != class or (row.invID != 0 and row.invID != self.id) or row.data["transaction.inventory"] ) then return false, "NO_SUCH_ITEM" end
    if ( !marauth.item.row:SetOwner(rowID, self.id) ) then return false, "BUSY" end

    self.items[rowID] = {
        class = class,
        x     = tonumber(x) or 1,
        y     = tonumber(y) or 1,
    }

    return true
end

-- Removes an entry from the items map. Does NOT delete the marauth_items row: used by Equip/Wear (which transfer ownership) and RemoveRow (which DOES separately call item.row:Delete). Clears the back-link so the recovery sweep doesn't reclaim a row that's now equipped/worn/dropped.
function INVENTORY:_DetachItem(rowID)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    if ( !rowID ) then return false end
    if ( !self.items[rowID] ) then return false end

    self.items[rowID] = nil
    marauth.item.row:SetOwner(rowID, 0)

    return true
end

-- Resolves the character for an inventory mutator. Callers may pass `nil` and rely on the inventory's owning player having a loaded character; the public Equip/Wear/Unequip/Unwear/Grant* methods accept that and use this helper to fill it in. Returns nil when no online owner or no active character is available.
function INVENTORY:_ResolveCharacter(character)
    if ( istable(character) ) then return character end

    local owner = self:GetOwner()
    if ( !IsValid(owner) ) then return nil end

    return owner:GetCharacter()
end

-- ---------------------------------------------------------------------------
-- Add / Remove mutators
-- ---------------------------------------------------------------------------
-- All three add variants share the same `(bSuccess, rowIDs|rowID, code)` shape so callers don't have to remember which one returns what. Each row is its own `marauth_items` entry; stacking is a UI concern (same-class rows can share `(x, y)` up to the registry's `maxStack`).
--
-- One-row helper: creates a fresh row of `class` at `(x, y)` and attaches it. Used by both `AddItem` (when the caller doesn't care about position) and `AddItemAt` (when they do).
local function attachFreshRow(self, definition, data, x, y)
    local rowID = marauth.item.row:Insert(definition.id, data, self.id)
    if ( !rowID ) then return nil end

    self:_AttachItem(rowID, definition.id, x, y)

    return rowID
end

--- Adds `count` items of `class` to existing stacks before using empty positions. Each item is its own `marauth_items` row. The return shape is consistent across all add/remove methods: `(bSuccess, rowIDs, code)`. `bSuccess` is true iff every requested item landed.
---@realm server
---@param class string Item registry id.
---@param count? number How many to add. Defaults to 1.
---@param data? table Per-instance extras shared by every row.
---@return boolean bSuccess
---@return table rowIDs Array of allocated row ids (may be shorter than `count` on partial placement).
---@return string|nil code Failure code: `UNKNOWN_CLASS` or `NO_SPACE`.
function INVENTORY:AddItem(class, count, data)
    if ( self.bAtomicExchange ) then return false, {}, "BUSY" end

    count = math.max(1, tonumber(count) or 1)

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then
        marauth.util:PrintWarning("[INVENTORY] AddItem: unknown class \"" .. tostring(class) .. "\"")
        return false, {}, "UNKNOWN_CLASS"
    end

    local nextAnchor = self:GetPlacer(definition.id)
    local rowIDs = {}
    for _ = 1, count do
        local x, y = nextAnchor()
        if ( !x ) then break end

        local rowID = attachFreshRow(self, definition, data, x, y)
        if ( !rowID ) then break end

        rowIDs[#rowIDs + 1] = rowID
    end

    if ( rowIDs[1] != nil ) then self:InventoryChanged() end
    if ( #rowIDs < count ) then return false, rowIDs, "NO_SPACE" end

    return true, rowIDs
end

--- Adds one item of `class` at the specific `(x, y)` cell. Fails when the cell is occupied: does NOT fall back to find-first-empty, since callers that want that behaviour should call `AddItem` instead.
---@realm server
---@param class string Item registry id.
---@param x number Target top-left cell column.
---@param y number Target top-left cell row.
---@param data? table Per-instance extras.
---@return boolean bSuccess
---@return number|nil rowID On success.
---@return string|nil code Failure code: `UNKNOWN_CLASS`, `BLOCKED`, or `INSERT_FAILED`.
function INVENTORY:AddItemAt(class, x, y, data)
    if ( self.bAtomicExchange ) then return false, nil, "BUSY" end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, nil, "UNKNOWN_CLASS" end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    if ( !self:IsBackpackRectFree(x, y, width, height, nil, definition.id) ) then
        return false, nil, "BLOCKED"
    end

    local rowID = attachFreshRow(self, definition, data, x, y)
    if ( !rowID ) then return false, nil, "INSERT_FAILED" end

    self:InventoryChanged()

    return true, rowID
end

-- Takes a row out of the items map and deletes it. The delete makes the ownership write `_DetachItem` would add pointless, so the map entry is cleared directly.
local function destroyRow(self, rowID)
    self.items[rowID] = nil
    marauth.item.row:Delete(rowID)
end

--- Removes up to `count` rows whose class matches the given identifier from the backpack, notifying listeners once rather than per row. Equipped / worn rows are left alone (use `Unequip` / `Unwear` first if you need to destroy those). Returns the rowIDs that were destroyed.
---@realm server
---@param class string Item registry id.
---@param count? number How many to remove. Defaults to 1.
---@return boolean bSuccess True when `count` items were removed; false when fewer matched.
---@return table rowIDs Array of removed row ids (may be shorter than `count` when the inventory had fewer matching rows).
---@return string|nil code Failure code: `UNKNOWN_CLASS` or `NOT_ENOUGH`.
function INVENTORY:RemoveItem(class, count)
    if ( self.bAtomicExchange ) then return false, {}, "BUSY" end

    count = math.max(1, tonumber(count) or 1)

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, {}, "UNKNOWN_CLASS" end

    local targets = {}
    for rowID, entry in pairs(self.items) do
        if ( istable(entry) and entry.class == definition.id ) then
            targets[#targets + 1] = rowID
            if ( #targets >= count ) then break end
        end
    end

    for i = 1, #targets do
        destroyRow(self, targets[i])
    end

    if ( targets[1] != nil ) then self:InventoryChanged() end
    if ( #targets < count ) then return false, targets, "NOT_ENOUGH" end

    return true, targets
end

--- Permanently destroys an item row by its row id. Removes it from the inventory map AND deletes the underlying `marauth_items` row. Use this when you already have a rowID; for class-keyed removal use `RemoveItem`.
---@realm server
---@param rowID number The marauth_items row id to destroy.
---@return boolean bSuccess
---@return string|nil code Failure code: `NO_SUCH_ROW`.
function INVENTORY:RemoveRow(rowID)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    if ( !rowID or !istable(self.items[rowID]) ) then
        marauth.util:PrintWarning("[INVENTORY] RemoveRow on invalid rowID " .. tostring(rowID))
        return false, "NO_SUCH_ROW"
    end

    destroyRow(self, rowID)
    self:InventoryChanged()

    return true
end

-- Clears every occupied equipment slot on the character and deletes the backing marauth_items rows. The misc branch is a per-index map so it has to recurse one level; the rest of the slots are flat numeric ids.
local function destroyEquipmentRows(character)
    local equipment = character.equipment
    if ( !istable(equipment) ) then return end

    for slotKey, value in pairs(equipment) do
        if ( isnumber(value) and value > 0 ) then
            character:SetEquipment(slotKey, nil, nil)
            marauth.item.row:Delete(value)
            continue
        end

        if ( !istable(value) ) then continue end

        for miscIndex, rowID in pairs(value) do
            if ( !isnumber(rowID) or rowID <= 0 ) then continue end

            character:SetEquipment(slotKey, miscIndex, nil)
            marauth.item.row:Delete(rowID)
        end
    end
end

-- Clears every occupied apparel slot on the character and deletes the backing marauth_items rows.
local function destroyApparelRows(character)
    local apparel = character.apparel
    if ( !istable(apparel) ) then return end

    for slotKey, rowID in pairs(apparel) do
        if ( !isnumber(rowID) or rowID <= 0 ) then continue end

        character:SetApparel(slotKey, nil)
        marauth.item.row:Delete(rowID)
    end
end

--- Permanently destroys every item the character holds: equipment slots, apparel slots, and the backpack. RowIDs are collected up-front so the deletes don't tear the iterators we're walking, and the per-row equip/wear hooks are skipped: we settle the player-side state (managed SWEPs, bodygroup recompute) once at the end so listeners aren't paid to rebuild between every removal. Fires `OnInventoryWipeBegin(inventory, character)` before any rows are deleted so listeners that need per-row data (e.g. release external state stamped onto `marauth.item.row` data blobs) can still read it.
---@realm server
---@param character? table When supplied, equipment / apparel slots on the character are wiped too.
function INVENTORY:Wipe(character)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    hook.Run("OnInventoryWipeBegin", self, character)

    if ( istable(character) ) then
        destroyEquipmentRows(character)
        destroyApparelRows(character)
    end

    local rowIDs = {}
    for rowID in self:Items_Iter() do
        rowIDs[#rowIDs + 1] = rowID
    end

    for i = 1, #rowIDs do
        destroyRow(self, rowIDs[i])
    end

    self:InventoryChanged()

    if ( !istable(character) ) then
        hook.Run("OnInventoryWiped", self, nil)
        return
    end

    local owner = self:GetOwner()
    if ( marauth.util:IsValidPlayer(owner) ) then
        character:ApplyLoadout()
        character:ApplyApparel()
    end

    hook.Run("OnInventoryWiped", self, character)
end

-- ---------------------------------------------------------------------------
-- Move
-- ---------------------------------------------------------------------------

--- Swaps two misc-slot rowIDs on the owning character. Used by the inventory UI to let players reorganise their misc bar by drag-and-drop. A swap where the destination is empty acts as a move (source becomes nil, destination receives the source rowID). Only misc supports this; the other equipment slots are type-specific and can't trade rows.
---@realm server
---@param character table The inventory's owner. Net hook enforces ownership.
---@param fromIndex number 1..MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE
---@param toIndex number 1..MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, or `EMPTY_SOURCE` on failure.
function INVENTORY:SwapMisc(character, fromIndex, toIndex)
    if ( self.bAtomicExchange ) then return false, "BUSY" end
    if ( !istable(character) ) then return false, "NO_CHARACTER" end

    if ( !self:IsValidEquipmentSlot(MARAUTH_EQUIPMENT_MISC, fromIndex) ) then return false, "BAD_SLOT" end
    if ( !self:IsValidEquipmentSlot(MARAUTH_EQUIPMENT_MISC, toIndex) ) then return false, "BAD_SLOT" end

    fromIndex, toIndex = tonumber(fromIndex), tonumber(toIndex)
    if ( fromIndex == toIndex ) then return true end

    local fromRow = character:GetEquipment(MARAUTH_EQUIPMENT_MISC, fromIndex)
    if ( !fromRow or fromRow <= 0 ) then return false, "EMPTY_SOURCE" end

    local toRow = character:GetEquipment(MARAUTH_EQUIPMENT_MISC, toIndex)

    character:SetEquipment(MARAUTH_EQUIPMENT_MISC, toIndex, fromRow)
    character:SetEquipment(MARAUTH_EQUIPMENT_MISC, fromIndex, toRow)

    self:InventoryChanged()

    return true
end

--- Repositions a row to (x, y), swapping with an incompatible destination stack when both footprints fit.
---@realm server
---@param rowID number The row id to reposition.
---@param x number Destination top-left column.
---@param y number Destination top-left row.
---@return boolean ok
---@return string|nil failureCode `NO_SUCH_ITEM` or `BLOCKED` on failure.
function INVENTORY:MoveItem(rowID, x, y)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    local entry, definition = self:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    if ( !self:IsBackpackRectFree(x, y, width, height, rowID, definition.id) ) then
        local targetRows, targetX, targetY = self:GetStackSwap(rowID, x, y, true)
        if ( !targetRows ) then return false, "BLOCKED" end

        for _, id in ipairs(targetRows) do
            self.items[id].x = entry.x
            self.items[id].y = entry.y
        end

        x, y = targetX, targetY
    end

    entry.x = tonumber(x)
    entry.y = tonumber(y)
    self:InventoryChanged()

    return true
end

--- Repositions every row of `rowID`'s class sharing the source anchor to (x, y) atomically. Used by the inventory grid for stack drags so the per-row N-message pattern (which the net cooldown gate would swallow past the first message) collapses to a single round trip.
---
--- Combines compatible stacks or swaps incompatible stacks when both footprints fit; on failure no row is moved.
---@realm server
---@param rowID number Anchor row id; the dragged stack's identifier.
---@param x number Destination top-left column.
---@param y number Destination top-left row.
---@return boolean ok
---@return string|nil failureCode `NO_SUCH_ITEM` or `BLOCKED` on failure.
function INVENTORY:MoveStack(rowID, x, y)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    local entry, definition = self:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    local oldX, oldY = entry.x, entry.y
    x, y = tonumber(x), tonumber(y)
    if ( !x or !y ) then return false, "BLOCKED" end
    if ( oldX == x and oldY == y ) then return true end

    local class = entry.class
    local stackIDs = {}
    local excludeSet = {}
    for otherID, otherEntry in pairs(self.items) do
        if ( !istable(otherEntry) ) then continue end

        if ( otherEntry.class == class and otherEntry.x == oldX and otherEntry.y == oldY ) then
            stackIDs[#stackIDs + 1] = otherID
            excludeSet[otherID] = true
        end
    end

    if ( #stackIDs == 0 ) then return false, "NO_SUCH_ITEM" end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    if ( !self:IsBackpackRectFreeForStack(x, y, width, height, excludeSet, class, #stackIDs) ) then
        local targetRows, targetX, targetY = self:GetStackSwap(rowID, x, y)
        if ( !targetRows ) then return false, "BLOCKED" end

        for _, id in ipairs(targetRows) do
            self.items[id].x = oldX
            self.items[id].y = oldY
        end

        x, y = targetX, targetY
    end

    for _, id in ipairs(stackIDs) do
        local row = self.items[id]
        if ( istable(row) ) then
            row.x = x
            row.y = y
        end
    end

    self:InventoryChanged()

    return true
end

--- Splits `takeCount` rows out of the source anchor into a new stack at the first available position. Source must have more than `takeCount` rows (you can't split off the entire stack: that's just a Move).
---@realm server
---@param rowID number Anchor row id of the source stack.
---@param takeCount number How many rows to peel off into a new stack.
---@return boolean ok
---@return string|nil failureCode `BAD_AMOUNT`, `NO_SUCH_ITEM`, `WHOLE_STACK`, or `NO_SPACE` on failure.
function INVENTORY:SplitStack(rowID, takeCount)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    rowID = tonumber(rowID)
    takeCount = tonumber(takeCount)
    if ( !takeCount or takeCount < 1 or takeCount != math.floor(takeCount) ) then return false, "BAD_AMOUNT" end

    local entry, definition = self:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    local class = entry.class
    local oldX, oldY = entry.x, entry.y

    local stackIDs = {}
    for otherID, otherEntry in pairs(self.items) do
        if ( !istable(otherEntry) ) then continue end

        if ( otherEntry.class == class and otherEntry.x == oldX and otherEntry.y == oldY ) then
            stackIDs[#stackIDs + 1] = otherID
        end
    end

    if ( takeCount >= #stackIDs ) then return false, "WHOLE_STACK" end

    table.sort(stackIDs)
    local takeIDs = {}
    local excludeSet = {}
    for _, id in ipairs(stackIDs) do
        if ( id == rowID ) then continue end

        takeIDs[#takeIDs + 1] = id
        excludeSet[id] = true
        if ( #takeIDs >= takeCount ) then break end
    end

    if ( #takeIDs < takeCount ) then return false, "WHOLE_STACK" end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    local newX, newY = self:FindFirstEmptyPositionExcluding(class, excludeSet, takeCount)
    if ( !newX ) then return false, "NO_SPACE" end

    if ( newX == oldX and newY == oldY ) then
        newX, newY = self:FindFirstEmptyPositionExcluding(class, excludeSet, takeCount, oldX, oldY)
        if ( !newX ) then return false, "NO_SPACE" end
    end

    if ( !self:IsBackpackRectFreeForStack(newX, newY, width, height, excludeSet, class, takeCount) ) then
        return false, "NO_SPACE"
    end

    for _, id in ipairs(takeIDs) do
        local row = self.items[id]
        if ( istable(row) ) then
            row.x = newX
            row.y = newY
        end
    end

    self:InventoryChanged()

    return true
end

--- Rearranges every row into the layout `GetSortedLayout` plans. All or nothing: a layout that doesn't fit moves no row, and an inventory that is already sorted changes nothing and saves nothing.
---@realm server
---@return boolean ok
---@return string|nil failureCode `BUSY` or `NO_SPACE` on failure.
function INVENTORY:Sort()
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    local layout = self:GetSortedLayout()
    if ( !layout ) then return false, "NO_SPACE" end

    local bChanged = false
    for rowID, cell in pairs(layout) do
        local entry = self.items[rowID]
        if ( entry.x != cell.x or entry.y != cell.y ) then
            entry.x = cell.x
            entry.y = cell.y
            bChanged = true
        end
    end

    if ( bChanged ) then self:InventoryChanged() end

    return true
end

-- ---------------------------------------------------------------------------
-- Equip / Unequip (lives on the character; inventory orchestrates)
-- ---------------------------------------------------------------------------
-- Slot accessors moved to `meta/sh_character.lua` as `CHARACTER:GetEquipment` / `:SetEquipment` / `:GetApparel` / `:SetApparel`. The orchestration below uses them directly.

--- Moves an inventory row into a named equipment slot on the character. If the slot is occupied, the previous occupant returns to an existing stack or empty position in the inventory. Fails if there's no room for the swap.
---@realm server
---@param character? table The character that owns this inventory. Defaults to the inventory's online owner's active character when nil.
---@param rowID number The inventory row id to equip.
---@param slotKey string Target equipment slot key.
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NO_SUCH_ITEM`, `WRONG_KIND`, `WRONG_SLOT`, `ITEM_BROKEN`, `ISSUED_NO_UNEQUIP`, or `NO_SPACE` on failure.
function INVENTORY:Equip(character, rowID, slotKey, miscIndex)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidEquipmentSlot(slotKey, miscIndex) ) then return false, "BAD_SLOT" end

    rowID = tonumber(rowID)
    local entry, definition = self:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end
    if ( definition.equipSlot != slotKey ) then return false, "WRONG_SLOT" end

    if ( marauth.durability:IsBroken(rowID) ) then return false, MARAUTH_INVENTORY_FAIL_ITEM_BROKEN end

    local previousID = character:GetEquipment(slotKey, miscIndex)
    local previousDefinition

    if ( previousID and tonumber(previousID) == rowID ) then
        self:_DetachItem(rowID)
        self:InventoryChanged()
        return true
    end

    if ( previousID and previousID > 0 ) then
        if ( marauth.item.row:GetData(previousID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

        local prevClass = marauth.item.row:GetClass(previousID)
        if ( prevClass == "" ) then
            character:SetEquipment(slotKey, miscIndex, nil)
            previousID = nil
        else
            local px, py = self:FindStackOrEmptyPosition(prevClass, rowID)
            if ( !px ) then return false, "NO_SPACE" end

            previousDefinition = marauth.item:Get(prevClass)

            character:CaptureWeaponClip(previousID)

            self:_AttachItem(previousID, prevClass, px, py)
        end
    end

    self:_DetachItem(rowID)
    character:SetEquipment(slotKey, miscIndex, rowID)

    self:InventoryChanged()

    if ( previousID and istable(previousDefinition) ) then
        hook.Run("OnItemUnequipped", self, previousDefinition, previousID, slotKey, miscIndex)
    end

    hook.Run("OnItemEquipped", self, definition, rowID, slotKey, miscIndex)

    return true
end

--- Moves an equipped row back into the inventory, preferring an existing stack when no destination is specified. Fails when the inventory is too full to receive it.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
---@param slotKey string Equipment slot key to clear.
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@param targetX? number Destination column; automatic placement prefers existing stacks when omitted.
---@param targetY? number Destination row; automatic placement prefers existing stacks when omitted.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NOT_EQUIPPED`, `NO_SUCH_ITEM`, `ISSUED_NO_UNEQUIP`, `UNEQUIP_BLOCKED`, `BLOCKED`, or `NO_SPACE` on failure.
---@return any reason Extra context returned by `canUnequip` when the unequip is blocked.
function INVENTORY:Unequip(character, slotKey, miscIndex, targetX, targetY)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidEquipmentSlot(slotKey, miscIndex) ) then return false, "BAD_SLOT" end

    local rowID = character:GetEquipment(slotKey, miscIndex)
    if ( !rowID or rowID <= 0 ) then return false, "NOT_EQUIPPED" end
    if ( marauth.item.row:GetData(rowID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

    local class = marauth.item.row:GetClass(rowID)
    if ( class == "" ) then
        character:SetEquipment(slotKey, miscIndex, nil)
        self:InventoryChanged()
        return false, "NO_SUCH_ITEM"
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    if ( isfunction(definition.canUnequip) ) then
        local owner = self:GetOwner()
        local ok, reason = definition:canUnequip(owner, character, rowID, slotKey, miscIndex)
        if ( ok == false ) then return false, "UNEQUIP_BLOCKED", reason end
    end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    local x, y
    targetX, targetY = tonumber(targetX), tonumber(targetY)
    if ( targetX and targetY ) then
        if ( !self:IsBackpackRectFree(targetX, targetY, width, height, nil, class) ) then return false, "BLOCKED" end

        x, y = targetX, targetY
    else
        x, y = self:FindStackOrEmptyPosition(class)
        if ( !x ) then return false, "NO_SPACE" end
    end

    character:CaptureWeaponClip(rowID)

    character:SetEquipment(slotKey, miscIndex, nil)
    self:_AttachItem(rowID, class, x, y)

    self:InventoryChanged()
    hook.Run("OnItemUnequipped", self, definition, rowID, slotKey, miscIndex)

    return true
end

--- Clears an equipment slot without handing the row back to the backpack, leaving it loose for the caller to place somewhere else. The world drop path is the one consumer. Everything `Unequip` does apart from the grid placement happens here too: the `canUnequip` veto, the magazine capture, and the `OnItemUnequipped` hook that strips the SWEP off the player. The `marauth_items` row is deliberately left alive (equipped rows are already detached from the grid), so whoever calls this owns it afterwards and must either re-home it or delete it.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
---@param slotKey string Equipment slot key to clear.
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NOT_EQUIPPED`, `NO_SUCH_ITEM`, `ISSUED_NO_UNEQUIP`, or `UNEQUIP_BLOCKED` on failure.
---@return any reason Extra context returned by `canUnequip` when the release is blocked.
function INVENTORY:ReleaseEquipment(character, slotKey, miscIndex)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidEquipmentSlot(slotKey, miscIndex) ) then return false, "BAD_SLOT" end

    local rowID = character:GetEquipment(slotKey, miscIndex)
    if ( !rowID or rowID <= 0 ) then return false, "NOT_EQUIPPED" end
    if ( marauth.item.row:GetData(rowID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

    local class = marauth.item.row:GetClass(rowID)
    if ( class == "" ) then
        character:SetEquipment(slotKey, miscIndex, nil)
        self:InventoryChanged()
        return false, "NO_SUCH_ITEM"
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    if ( isfunction(definition.canUnequip) ) then
        local owner = self:GetOwner()
        local ok, reason = definition:canUnequip(owner, character, rowID, slotKey, miscIndex)
        if ( ok == false ) then return false, "UNEQUIP_BLOCKED", reason end
    end

    character:CaptureWeaponClip(rowID)

    character:SetEquipment(slotKey, miscIndex, nil)

    self:InventoryChanged()
    hook.Run("OnItemUnequipped", self, definition, rowID, slotKey, miscIndex)

    return true
end

-- Shorthand for unequipping a single equipment slot.

--- Unequips the primary-weapon slot back into the inventory.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
function INVENTORY:StripPrimary(character)   return self:Unequip(character, MARAUTH_EQUIPMENT_PRIMARY)   end

--- Unequips the secondary-weapon slot back into the inventory.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
function INVENTORY:StripSecondary(character) return self:Unequip(character, MARAUTH_EQUIPMENT_SECONDARY) end

--- Unequips the tertiary-weapon slot back into the inventory.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
function INVENTORY:StripTertiary(character)  return self:Unequip(character, MARAUTH_EQUIPMENT_TERTIARY)  end

--- Unequips the armor slot back into the inventory.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
function INVENTORY:StripArmor(character)     return self:Unequip(character, MARAUTH_EQUIPMENT_ARMOR)     end

-- ---------------------------------------------------------------------------
-- Wear / Unwear (apparel)
-- ---------------------------------------------------------------------------

--- Moves an inventory row into a named apparel slot on the character. Mirror of Equip for the apparel system; same swap-back semantics.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
---@param rowID number The inventory row id to wear.
---@param slotKey string Target apparel slot key.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NO_SUCH_ITEM`, `WRONG_KIND`, `WRONG_SLOT`, `ITEM_BROKEN`, `ISSUED_NO_UNEQUIP`, or `NO_SPACE` on failure.
function INVENTORY:Wear(character, rowID, slotKey)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidApparelSlot(slotKey) ) then return false, "BAD_SLOT" end

    rowID = tonumber(rowID)
    local entry, definition = self:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end
    if ( definition.apparelSlot != slotKey ) then return false, "WRONG_SLOT" end
    if ( marauth.durability:IsBroken(rowID) ) then return false, MARAUTH_INVENTORY_FAIL_ITEM_BROKEN end

    local previousID = character:GetApparel(slotKey)

    if ( previousID and tonumber(previousID) == rowID ) then
        self:_DetachItem(rowID)
        self:InventoryChanged()
        return true
    end

    if ( previousID and previousID > 0 ) then
        if ( marauth.item.row:GetData(previousID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

        local prevClass = marauth.item.row:GetClass(previousID)
        if ( prevClass == "" ) then
            character:SetApparel(slotKey, nil)
        else
            local px, py = self:FindStackOrEmptyPosition(prevClass, rowID)
            if ( !px ) then return false, "NO_SPACE" end

            self:_AttachItem(previousID, prevClass, px, py)
        end
    end

    self:_DetachItem(rowID)
    character:SetApparel(slotKey, rowID)

    self:InventoryChanged()
    hook.Run("OnApparelWorn", self, definition, rowID, slotKey)

    return true
end

--- Moves a worn row back into the inventory, preferring an existing stack when no destination is specified. Mirror of Unequip for the apparel system.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
---@param slotKey string Apparel slot key to clear.
---@param targetX? number Destination column; automatic placement prefers existing stacks when omitted.
---@param targetY? number Destination row; automatic placement prefers existing stacks when omitted.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NOT_WORN`, `NO_SUCH_ITEM`, `ISSUED_NO_UNEQUIP`, `UNEQUIP_BLOCKED`, `BLOCKED`, or `NO_SPACE` on failure.
---@return any reason Extra context returned by `canUnequip` when the unwear is blocked.
function INVENTORY:Unwear(character, slotKey, targetX, targetY)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidApparelSlot(slotKey) ) then return false, "BAD_SLOT" end

    local rowID = character:GetApparel(slotKey)
    if ( !rowID or rowID <= 0 ) then return false, "NOT_WORN" end
    if ( marauth.item.row:GetData(rowID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

    local class = marauth.item.row:GetClass(rowID)
    if ( class == "" ) then
        character:SetApparel(slotKey, nil)
        self:InventoryChanged()
        return false, "NO_SUCH_ITEM"
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    if ( isfunction(definition.canUnequip) ) then
        local owner = self:GetOwner()
        local ok, reason = definition:canUnequip(owner, character, rowID, slotKey)
        if ( ok == false ) then return false, "UNEQUIP_BLOCKED", reason end
    end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    local x, y
    targetX, targetY = tonumber(targetX), tonumber(targetY)
    if ( targetX and targetY ) then
        if ( !self:IsBackpackRectFree(targetX, targetY, width, height, nil, class) ) then return false, "BLOCKED" end

        x, y = targetX, targetY
    else
        x, y = self:FindStackOrEmptyPosition(class)
        if ( !x ) then return false, "NO_SPACE" end
    end

    character:SetApparel(slotKey, nil)
    self:_AttachItem(rowID, class, x, y)

    self:InventoryChanged()
    hook.Run("OnApparelRemoved", self, definition, rowID, slotKey)

    return true
end

--- Apparel counterpart to `ReleaseEquipment`: clears a worn slot and leaves the row loose for the caller to place. Runs the same `canUnequip` veto and fires `OnApparelRemoved`, so the bodygroup listener puts the model back the way it should be.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character when nil.
---@param slotKey string Apparel slot key to clear.
---@return boolean ok
---@return string|nil failureCode `NO_CHARACTER`, `BAD_SLOT`, `NOT_WORN`, `NO_SUCH_ITEM`, `ISSUED_NO_UNEQUIP`, or `UNEQUIP_BLOCKED` on failure.
---@return any reason Extra context returned by `canUnequip` when the release is blocked.
function INVENTORY:ReleaseApparel(character, slotKey)
    if ( self.bAtomicExchange ) then return false, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end
    if ( !self:IsValidApparelSlot(slotKey) ) then return false, "BAD_SLOT" end

    local rowID = character:GetApparel(slotKey)
    if ( !rowID or rowID <= 0 ) then return false, "NOT_WORN" end
    if ( marauth.item.row:GetData(rowID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

    local class = marauth.item.row:GetClass(rowID)
    if ( class == "" ) then
        character:SetApparel(slotKey, nil)
        self:InventoryChanged()
        return false, "NO_SUCH_ITEM"
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    if ( isfunction(definition.canUnequip) ) then
        local owner = self:GetOwner()
        local ok, reason = definition:canUnequip(owner, character, rowID, slotKey)
        if ( ok == false ) then return false, "UNEQUIP_BLOCKED", reason end
    end

    character:SetApparel(slotKey, nil)

    self:InventoryChanged()
    hook.Run("OnApparelRemoved", self, definition, rowID, slotKey)

    return true
end

-- ---------------------------------------------------------------------------
-- Grant helpers (create-and-equip / create-and-wear in one call)
-- ---------------------------------------------------------------------------
-- These replace the dispenser-style 5-call pattern (`marauth.item.row:Insert` → `character:SetEquipment` → `marauth.item.row:SetOwner` → `InventoryChanged` → `hook.Run`) with a single primitive that returns the new rowID. The slot must be empty: if you need swap-back semantics, equip the item normally via `Equip` after `AddItem`.

--- Mints a fresh `marauth_items` row of `class` and equips it directly into the named slot. Skips the inventory grid entirely: the row goes straight from creation to the equipment table. Returns the new rowID so callers can stamp follow-up state (e.g. dispenser source-NPC ids) onto its data blob via `marauth.item.row:UpdateData`, or pass the data up-front via the `data` parameter.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character.
---@param class string Item registry id.
---@param slotKey string Target equipment slot key.
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@param data? table Per-instance extras stamped onto the new row.
---@return boolean bSuccess
---@return number|nil rowID On success.
---@return string|nil code Failure code: `NO_CHARACTER`, `UNKNOWN_CLASS`, `WRONG_KIND`, `WRONG_SLOT`, `BAD_SLOT`, `SLOT_OCCUPIED`, `INSERT_FAILED`.
function INVENTORY:GrantEquipped(character, class, slotKey, miscIndex, data)
    if ( self.bAtomicExchange ) then return false, nil, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, nil, "NO_CHARACTER" end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, nil, "UNKNOWN_CLASS" end
    if ( definition.equipSlot != slotKey ) then return false, nil, "WRONG_SLOT" end
    if ( !self:IsValidEquipmentSlot(slotKey, miscIndex) ) then return false, nil, "BAD_SLOT" end

    local existing = character:GetEquipment(slotKey, miscIndex)
    if ( existing and existing > 0 ) then return false, nil, "SLOT_OCCUPIED" end

    local rowID = marauth.item.row:Insert(definition.id, data, 0)
    if ( !rowID ) then return false, nil, "INSERT_FAILED" end

    character:SetEquipment(slotKey, miscIndex, rowID)
    self:InventoryChanged()
    hook.Run("OnItemEquipped", self, definition, rowID, slotKey, miscIndex)

    return true, rowID
end

--- Mirror of `GrantEquipped` for the apparel system: mints a fresh row and wears it directly without ever passing through the backpack grid.
---@realm server
---@param character? table Defaults to the inventory's online owner's active character.
---@param class string Item registry id.
---@param slotKey string Target apparel slot key.
---@param data? table Per-instance extras stamped onto the new row.
---@return boolean bSuccess
---@return number|nil rowID On success.
---@return string|nil code Failure code: `NO_CHARACTER`, `UNKNOWN_CLASS`, `WRONG_KIND`, `WRONG_SLOT`, `BAD_SLOT`, `SLOT_OCCUPIED`, `INSERT_FAILED`.
function INVENTORY:GrantWorn(character, class, slotKey, data)
    if ( self.bAtomicExchange ) then return false, nil, "BUSY" end

    character = self:_ResolveCharacter(character)
    if ( !istable(character) ) then return false, nil, "NO_CHARACTER" end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, nil, "UNKNOWN_CLASS" end
    if ( definition.apparelSlot != slotKey ) then return false, nil, "WRONG_SLOT" end
    if ( !self:IsValidApparelSlot(slotKey) ) then return false, nil, "BAD_SLOT" end

    local existing = character:GetApparel(slotKey)
    if ( existing and existing > 0 ) then return false, nil, "SLOT_OCCUPIED" end

    local rowID = marauth.item.row:Insert(definition.id, data, 0)
    if ( !rowID ) then return false, nil, "INSERT_FAILED" end

    character:SetApparel(slotKey, rowID)
    self:InventoryChanged()
    hook.Run("OnApparelWorn", self, definition, rowID, slotKey)

    return true, rowID
end
