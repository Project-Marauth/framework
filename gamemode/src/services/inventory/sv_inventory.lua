--- Server-only inventory persistence + lifecycle. Operates on the new normalised schema: every item is a row in `marauth_items` (id, class, data); inventories store only positions (`marauth_inventories.items` = `{rowID: {x, y}}`); character equipment and apparel reference rows by id from columns on `marauth_characters`.
---
--- The INVENTORY:* metatable methods (mutators + ownership) live in `src/services/inventory/sv_meta.lua`. Per-character attachment (`CHARACTER:CreateInventory`, `CHARACTER:LoadInventory`) lives in `src/services/character/sv_meta.lua`. This file owns the top-level `marauth.inventory:*` persistence primitives, `Save` and `Restore`, which the character meta methods build on. The `marauth.item.row` registry lives in `src/services/item/sv_item.lua`. Engine-event forwarders (`OnInventoryChanged` x2, `OnInventoryExploit`) live in `src/hooks/sv_hooks.lua` and call the named delegates defined at the bottom of this file.
---@class marauth.inventory
marauth.inventory = marauth.inventory or {}

-- ---------------------------------------------------------------------------
-- Inventory persistence
-- ---------------------------------------------------------------------------

-- Strips the in-memory items map down to the DB shape: `{rowID: {x, y}}`. Class is denormalised in memory for UI lookup speed but redundant in the DB row (marauth_items.class is the source of truth).
local function buildItemsForSave(items)
    local stripped = {}
    if ( !istable(items) ) then return stripped end

    for rowID, entry in pairs(items) do
        if ( istable(entry) ) then
            stripped[tostring(rowID)] = {
                x = tonumber(entry.x) or 1,
                y = tonumber(entry.y) or 1,
            }
        end
    end

    return stripped
end

--- Persists an inventory to the database. Inserts a new row when the inventory has no ID, otherwise updates it.
---@realm server
---@param inventory table The inventory instance to persist.
---@param callback? function Invoked with `(success, inventoryOrError)`.
function marauth.inventory:Save(inventory, callback)
    if ( !istable(inventory) ) then
        if ( isfunction(callback) ) then callback(false, "Invalid inventory") end
        return
    end

    if ( inventory.bAtomicExchange ) then
        inventory.exchangeSaveCallbacks = inventory.exchangeSaveCallbacks or {}
        inventory.exchangeSaveCallbacks[#inventory.exchangeSaveCallbacks + 1] = isfunction(callback) and callback or function() end
        return
    end

    if ( inventory.bBot ) then
        if ( isfunction(callback) ) then callback(true, inventory) end
        return
    end

    local payload = {
        items  = marauth.util:EncodeJSON(buildItemsForSave(inventory.items)),
        data   = marauth.util:EncodeJSON(inventory.data),
        width  = tonumber(inventory.width)  or MARAUTH_INVENTORY_DEFAULT_WIDTH,
        height = tonumber(inventory.height) or MARAUTH_INVENTORY_DEFAULT_HEIGHT,
    }

    if ( !isnumber(inventory.id) ) then
        local query = marauth.mysql:Insert(marauth.database:Table("inventories"))
        query:Insert("items",  payload.items)
        query:Insert("data",   payload.data)
        query:Insert("width",  payload.width)
        query:Insert("height", payload.height)

        query:Callback(function(result, status, lastInsertID)
            if ( status == false ) then
                marauth.util:PrintError("Failed to insert inventory: " .. tostring(result))
                if ( isfunction(callback) ) then callback(false, result) end
                return
            end

            inventory.id = tonumber(lastInsertID)
            inventory.needsSaving = false
            self:Register(inventory)

            if ( isfunction(callback) ) then callback(true, inventory) end
        end)

        query:Execute()
        return
    end

    local query = marauth.mysql:Update(marauth.database:Table("inventories"))
    query:Update("items",  payload.items)
    query:Update("data",   payload.data)
    query:Update("width",  payload.width)
    query:Update("height", payload.height)
    query:Where("id", inventory.id)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("Failed to update inventory " .. tostring(inventory.id) .. ": " .. tostring(result))
            if ( isfunction(callback) ) then callback(false, result) end
            return
        end

        inventory.needsSaving = false
        if ( isfunction(callback) ) then callback(true, inventory) end
    end)

    query:Execute()
end

--- Loads an inventory by id. Two queries: one for the inventory row, a follow-up for every referenced marauth_items row. The hydrated inventory has class denormalised back into each items map entry.
---@realm server
---@param id number The inventory row id to restore.
---@param callback? function Invoked with `(success, inventoryOrError)`.
function marauth.inventory:Restore(id, callback)
    if ( !isnumber(id) or id < 1 ) then
        if ( isfunction(callback) ) then callback(false, "Invalid id") end
        return
    end

    local query = marauth.mysql:Select(marauth.database:Table("inventories"))
    query:Where("id", id)

    query:Callback(function(result, status)
        if ( status == false or !istable(result) ) then
            if ( isfunction(callback) ) then callback(false, "Inventory not found") end
            return
        end

        local row = result[1] or result
        if ( !istable(row) ) then
            if ( isfunction(callback) ) then callback(false, "Inventory not found") end
            return
        end

        local stripped = marauth.util:DecodeJSON(row.items, {})
        local idList = {}
        for rowID in pairs(stripped) do
            local n = tonumber(rowID)
            if ( n ) then idList[#idList + 1] = n end
        end

        marauth.item.row:HydrateMany(idList, function(_)
            local items = {}
            for rowID, pos in pairs(stripped) do
                local n = tonumber(rowID)
                local cached = n and marauth.item.row:Get(n) or nil
                if ( n and cached ) then
                    items[n] = {
                        class = cached.class,
                        x     = tonumber(pos.x) or 1,
                        y     = tonumber(pos.y) or 1,
                    }
                end
            end

            local inventory = marauth.inventory:Create({
                id     = tonumber(row.id),
                width  = tonumber(row.width),
                height = tonumber(row.height),
                items  = items,
                data   = marauth.util:DecodeJSON(row.data),
            })

            marauth.inventory:Register(inventory)

            local id = inventory:GetID()

            marauth.item.row:HydrateByInvID(id, function(_, rows)
                local recovered = 0
                for i = 1, #rows do
                    local r = rows[i]
                    if ( inventory.items[r.id] ) then continue end

                    local x, y = inventory:FindFirstEmptyPosition(r.class)
                    if ( !x ) then break end

                    inventory.items[r.id] = { class = r.class, x = x, y = y }
                    recovered = recovered + 1
                end

                if ( recovered > 0 ) then
                    marauth.util:PrintWarning(string.format(
                        "[Inventory] Recovered %d orphaned item row(s) for inventory %d",
                        recovered, id))
                    marauth.inventory:Save(inventory)
                end

                if ( isfunction(callback) ) then callback(true, inventory) end
            end)
        end)
    end)

    query:Execute()
end

-- INVENTORY:* mutator methods (InventoryChanged, _AttachItem, _DetachItem, AddItem, AddItemAt, RemoveItem, RemoveRow, MoveItem, Equip/Unequip/Strip*, Wear/Unwear, GrantEquipped, GrantWorn) live in `src/services/inventory/sv_meta.lua` alongside the networking helpers. The persistence routines below only need the mutator methods at call time, by which point the meta file has loaded.

-- ---------------------------------------------------------------------------
-- Named delegates for engine-event hooks. Forwarders live in `src/hooks/sv_hooks.lua`.
-- ---------------------------------------------------------------------------

--- Debounced client sync triggered by `OnInventoryChanged`.
---@realm server
---@param inventory table The inventory whose owner should be re-synced.
function marauth.inventory:OnChangedSync(inventory)
    if ( !istable(inventory) ) then return end

    inventory.pendingSync = true

    local timerName = "marauth.inventory.sync." .. tostring(inventory:GetID())
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, MARAUTH_CONFIG_INVENTORY_SYNC_DEBOUNCE, 1, function()
        if ( !istable(inventory) or !inventory.pendingSync ) then return end

        inventory.pendingSync = false
        inventory:NetworkToOwner()
    end)
end

--- Debounced DB save triggered by `OnInventoryChanged`. A short crash window (≤ `MARAUTH_CONFIG_INVENTORY_SAVE_DEBOUNCE`) is acceptable for dev; the disconnect / shutdown hooks flush synchronously.
---@realm server
---@param inventory table The inventory to schedule a save for.
function marauth.inventory:OnChangedSave(inventory)
    if ( !istable(inventory) ) then return end

    inventory.pendingSave = true

    local timerName = "marauth.inventory.save." .. tostring(inventory:GetID())
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, MARAUTH_CONFIG_INVENTORY_SAVE_DEBOUNCE, 1, function()
        if ( !istable(inventory) or !inventory.pendingSave ) then return end

        inventory.pendingSave = false
        marauth.inventory:Save(inventory)
    end)
end

--- Logs anti-exploit reports raised by inventory mutators.
---@realm server
---@param inventory table The inventory the exploit was raised against.
---@param code any Exploit code identifier.
---@param details table|any Extra context; arrays are concatenated into the log line.
function marauth.inventory:OnExploit(inventory, code, details)
    local owner = istable(inventory) and inventory:GetOwner() or nil
    local who   = IsValid(owner) and owner:SteamName() or "unknown"
    local invID = istable(inventory) and inventory:GetID() or 0
    local detailString = istable(details) and table.concat(details, ", ") or tostring(details)

    marauth.util:PrintWarning(string.format("[Inventory] Exploit code=%s for %s (inv %d): %s",
        tostring(code), who, invID, detailString))
end
