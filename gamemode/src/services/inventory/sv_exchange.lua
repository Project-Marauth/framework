--- Atomic inventory exchanges preserve rows in private escrow and publish only committed changes.
marauth.inventory.rowLocks = marauth.inventory.rowLocks or {}
local INVENTORY = marauth.inventory.meta
local ESCROW_KEY = "transaction.inventory"

--- Returns whether a row belongs to this inventory or its character's worn equipment.
---@param inventory table Inventory handle.
---@param rowID number Item row id.
---@return boolean bOwned
local function ownsRow(inventory, rowID)
    if ( inventory.items[rowID] ) then return true end

    local owner = inventory:GetOwner()
    local character = IsValid(owner) and owner:GetCharacter() or nil
    if ( !istable(character) ) then return false end

    for _, _, _, id in character:IterEquipment() do
        if ( id == rowID ) then return true end
    end

    for _, _, id in character:IterApparel() do
        if ( id == rowID ) then return true end
    end

    return false
end

--- Releases exchange locks and deferred saves after either commit or rollback.
---@param inventory table Inventory handle.
---@param locks table Set of locked row ids.
local function releaseLocks(inventory, locks)
    inventory.bAtomicExchange = nil
    for id in pairs(locks) do marauth.inventory.rowLocks[id] = nil end
    local progression = inventory.exchangeProgressionCallbacks
    inventory.exchangeProgressionCallbacks = nil

    if ( progression ) then
        for i = 1, #progression do progression[i]() end
    end

    local callbacks = inventory.exchangeSaveCallbacks
    inventory.exchangeSaveCallbacks = nil

    if ( callbacks ) then
        marauth.inventory:Save(inventory, function(ok, result)
            for i = 1, #callbacks do callbacks[i](ok, result) end
        end)
    end
end

--- Plans removals, escrow transfers, row updates, and combined placement without mutating live state.
---@param spec table Exchange specification.
---@return table|nil plan Planned SQL statements and resulting inventory.
---@return string|nil code Failure code.
function INVENTORY:PlanExchange(spec)
    if ( !istable(spec) or !isnumber(self.id) or self.id < 1 ) then return nil, "INVALID_EXCHANGE" end

    local plan = {
        items = table.Copy(self.items),
        cache = {},
        deleted = {},
        rows = {},
        detached = {},
        released = {},
        locks = {},
        statements = {},
    }
    local itemTable = marauth.database:Table("items")
    local inventoryTable = marauth.database:Table("inventories")
    local touched = {}
    local released = {}

    local function touch(id)
        if ( !isnumber(id) or id < 1 or id != math.floor(id) or touched[id] ) then return false end
        if ( marauth.inventory.rowLocks[id] ) then return false end

        touched[id] = true
        plan.locks[id] = true

        return true
    end

    local function removeRows(ids, bDetach)
        if ( !istable(ids) or #ids > 1024 ) then return false end

        for i = 1, #ids do
            local id = ids[i]
            local row = marauth.item.row:Get(id)
            if ( !touch(id) or !plan.items[id] or !row or row.invID != self.id ) then return false end
            if ( row.data.bIssued and !spec.bAllowIssued ) then return false end

            plan.items[id] = nil

            if ( bDetach ) then
                local data = table.Copy(row.data)
                data[ESCROW_KEY] = self.id
                plan.cache[id] = { class = row.class, data = data, invID = 0 }
                plan.detached[#plan.detached + 1] = { id = id, class = row.class, data = table.Copy(row.data) }
                plan.statements[#plan.statements + 1] = {
                    sql = "UPDATE " .. itemTable .. " SET invID = 0, data = ? WHERE id = ? AND invID = ?",
                    parameters = { marauth.util:EncodeJSON(data), id, self.id },
                }
            else
                plan.deleted[id] = true
                plan.statements[#plan.statements + 1] = { sql = "DELETE FROM " .. itemTable .. " WHERE id = ?", parameters = { id } }
            end
        end

        return true
    end

    if ( !removeRows(spec.remove or {}, false) or !removeRows(spec.detach or {}, true) ) then return nil, "NO_SUCH_ITEM" end

    for i = 1, #(spec.destroy or {}) do
        local id = spec.destroy[i]
        local row = marauth.item.row:Get(id)
        if ( !touch(id) or !row or row.invID != 0 or row.data[ESCROW_KEY] != self.id ) then return nil, "NOT_ESCROW_OWNER" end
        if ( row.data.bIssued and !spec.bAllowIssued ) then return nil, "ISSUED_ITEM" end

        plan.deleted[id] = true
        plan.statements[#plan.statements + 1] = { sql = "DELETE FROM " .. itemTable .. " WHERE id = ?", parameters = { id } }
    end

    if ( spec.release and (!istable(spec.release) or #spec.release > 16384) ) then return nil, "INVALID_EXCHANGE" end

    for _, id in ipairs(spec.release or {}) do
        local row = marauth.item.row:Get(id)
        if ( !touch(id) or !row or row.invID != 0 or row.data[ESCROW_KEY] != self.id ) then return nil, "NOT_ESCROW_OWNER" end
        if ( row.data.bIssued and !spec.bAllowIssued ) then return nil, "ISSUED_ITEM" end

        local data = table.Copy(row.data)
        data[ESCROW_KEY] = nil
        plan.cache[id] = {class = row.class, data = data, invID = 0}
        plan.released[#plan.released + 1] = id
        released[id] = true
        plan.statements[#plan.statements + 1] = {
            sql = "UPDATE " .. itemTable .. " SET data = ? WHERE id = ? AND invID = 0",
            parameters = {marauth.util:EncodeJSON(data), id},
        }
    end

    local simulation = marauth.inventory:Create({ id = self.id, width = self.width, height = self.height, items = plan.items })
    local placers = {}
    local function place(id, class, data, bFresh)
        if ( !marauth.item:Get(class) ) then return false, "UNKNOWN_CLASS" end

        placers[class] = placers[class] or simulation:GetPlacer(class)
        local x, y = placers[class]()
        if ( !x ) then return false, "NO_SPACE" end

        if ( bFresh ) then
            id = marauth.item.row:AllocateID()
            if ( !id ) then return false, "NOT_READY" end

            plan.statements[#plan.statements + 1] = {
                sql = "INSERT INTO " .. itemTable .. " (id, class, invID, data) VALUES (?, ?, ?, ?)",
                parameters = { id, class, self.id, marauth.util:EncodeJSON(data) },
            }
        else
            plan.statements[#plan.statements + 1] = {
                sql = "UPDATE " .. itemTable .. " SET invID = ?, data = ? WHERE id = ?",
                parameters = { self.id, marauth.util:EncodeJSON(data), id },
            }
        end

        simulation.items[id] = { class = class, x = x, y = y }
        plan.cache[id] = { class = class, data = data, invID = self.id }
        plan.rows[#plan.rows + 1] = id
        plan.locks[id] = true

        return true
    end

    for i = 1, #(spec.restore or {}) do
        local source = spec.restore[i]
        local row = istable(source) and marauth.item.row:Get(source.id) or nil
        if ( !row or !touch(source.id) or row.invID != 0 or row.data[ESCROW_KEY] != self.id or row.class != source.class ) then return nil, "NOT_ESCROW_OWNER" end

        local data = table.Copy(row.data)
        data[ESCROW_KEY] = nil
        local ok, code = place(source.id, row.class, data, false)
        if ( !ok ) then return nil, code end
    end

    if ( spec.pickup and (!istable(spec.pickup) or #spec.pickup > 1024) ) then return nil, "INVALID_EXCHANGE" end

    for _, id in ipairs(spec.pickup or {}) do
        local row = marauth.item.row:Get(id)
        if ( !touch(id) or !row or row.invID != 0 or row.data[ESCROW_KEY] ) then return nil, "ITEM_RESERVED" end

        local data = table.Copy(row.data)
        data["transaction.worldDrop"] = nil
        local ok, code = place(id, row.class, data, false)
        if ( !ok ) then return nil, code end
    end

    for i = 1, #(spec.give or {}) do
        local output = spec.give[i]
        local count = istable(output) and tonumber(output.count) or 0
        if ( !count or count < 1 or count > 1024 or count != math.floor(count) ) then return nil, "BAD_AMOUNT" end

        for _ = 1, count do
            local ok, code = place(nil, output.class, table.Copy(output.data or {}), true)
            if ( !ok ) then return nil, code end
        end
    end

    for i = 1, #(spec.updates or {}) do
        local update = spec.updates[i]
        local row = istable(update) and marauth.item.row:Get(update.id) or nil
        local bEscrow = row and row.invID == 0 and row.data[ESCROW_KEY] == self.id
        local planned = istable(update) and plan.cache[update.id] or nil
        local bTouched = planned and !plan.deleted[update.id] or (row and touch(update.id))
        if ( !row or !bTouched or (!ownsRow(self, update.id) and !bEscrow) or !istable(update.data) ) then return nil, "NO_SUCH_ITEM" end

        local data = table.Copy(update.data)
        local invID = planned and planned.invID or row.invID
        if ( invID == self.id ) then data[ESCROW_KEY] = nil end
        if ( released[update.id] ) then data[ESCROW_KEY] = nil end
        if ( bEscrow and invID == 0 and !released[update.id] ) then data[ESCROW_KEY] = self.id end
        plan.cache[update.id] = { class = row.class, data = data, invID = invID }
        plan.statements[#plan.statements + 1] = {
            sql = "UPDATE " .. itemTable .. " SET data = ? WHERE id = ?",
            parameters = { marauth.util:EncodeJSON(data), update.id },
        }
    end

    plan.items = simulation.items
    local stripped = {}
    for id, entry in pairs(plan.items) do stripped[tostring(id)] = { x = entry.x, y = entry.y } end
    plan.statements[#plan.statements + 1] = {
        sql = "UPDATE " .. inventoryTable .. " SET items = ?, data = ? WHERE id = ?",
        parameters = { marauth.util:EncodeJSON(stripped), marauth.util:EncodeJSON(self.data), self.id },
    }
    for i = 1, #(spec.statements or {}) do plan.statements[#plan.statements + 1] = spec.statements[i] end

    return plan
end

--- Commits a batch exchange with immutable escrow rows, combined placement, and deferred publication.
---@param spec table remove/detach/destroy/release/pickup row ids, restore rows, give manifests, updates, statements, prepare, publish.
---@param callback? function Receives success, result, failure code.
function INVENTORY:Exchange(spec, callback)
    local function reject(code)
        if ( isfunction(callback) ) then callback(false, nil, code) end
    end

    if ( self.bAtomicExchange ) then reject("BUSY") return end

    local plan, code = self:PlanExchange(spec)
    if ( !plan ) then reject(code) return end

    self.bAtomicExchange = true
    for id in pairs(self.items) do plan.locks[id] = true end
    for id in pairs(plan.locks) do marauth.inventory.rowLocks[id] = true end

    if ( isfunction(spec.prepare) ) then
        local ok, statements = pcall(spec.prepare, plan)
        if ( !ok or statements == false ) then releaseLocks(self, plan.locks) reject("PREPARE_FAILED") return end

        for i = 1, #(statements or {}) do plan.statements[#plan.statements + 1] = statements[i] end
    end

    marauth.database:Batch(plan.statements, function(reason, ok)
        if ( !ok ) then
            releaseLocks(self, plan.locks)
            reject("DATABASE_FAILED")
            return
        end

        self.items = plan.items
        for id in pairs(plan.deleted) do marauth.item.row.cache[id] = nil end
        for id, row in pairs(plan.cache) do marauth.item.row.cache[id] = row end
        self.needsSaving = false
        local result = {rows = plan.rows, detached = plan.detached, released = plan.released}
        if ( isfunction(spec.publish) ) then
            local published, errorText = pcall(spec.publish, result)
            if ( !published ) then marauth.util:PrintError("Exchange publication failed: " .. tostring(errorText)) end
        end

        releaseLocks(self, plan.locks)
        hook.Run("OnInventoryChanged", self)
        if ( isfunction(callback) ) then callback(true, result) end
    end)
end
