--- Server-only item subsystems. Hosts the master items-table cache (`marauth.item.row`), the per-player Use / Equip timer managers (`marauth.item.use`, `marauth.item.equip`), the issued-items pipeline (`marauth.item.issued`), and the world-drop lifecycle (`marauth.item.world`). Future server-only item lifecycle pieces (deploy, crafting yields, etc.) belong in this file too. Loads after `sh_item.lua` (sh_ files load before sv_ files via IncludeDirectory's realm-priority sort), so the `marauth.item` namespace is already established.
---@realm server

marauth.item = marauth.item or {}
marauth.item.row = marauth.item.row or {}
marauth.item.row.cache = marauth.item.row.cache or {}
-- Seeded on `OnDatabaseTablesReady` from `MAX(id)`. Stays nil until then; any AllocateID call before that point gets nil and the caller bails. In practice the inventory mutators run after a player connects, by which time the seed has long completed.
marauth.item.row.nextID = marauth.item.row.nextID or nil
marauth.item.use = marauth.item.use or {}
marauth.item.equip = marauth.item.equip or {}
marauth.item.issued = marauth.item.issued or {}
marauth.item.world = marauth.item.world or {}
marauth.item.world.playerDrops = marauth.item.world.playerDrops or {}

-- ---------------------------------------------------------------------------
-- marauth.item.row: server-side master items table cache + helpers
-- ---------------------------------------------------------------------------
-- One row per logical item instance ever created. The cache mirrors the `marauth_items` DB table for synchronous lookup and stays authoritative in-memory; every write goes through `marauth.database:Defer`, so a stack moving row by row commits as one transaction.

-- Builds a cache record from a raw DB row; the same shape used by both `HydrateMany` and `HydrateByInvID`.
local function cacheRowFromDB(row)
    return {
        class = tostring(row.class or ""),
        data  = marauth.util:DecodeJSON(row.data, {}),
        invID = tonumber(row.invID) or 0,
    }
end

-- Folds a query `result` into the cache and returns a flat array of the cached records (ids included) so callers can iterate without a second pass through `cache[id]`. With `bKeepCached` a row the cache already holds stays as it is, since the cache can be ahead of the database.
local function cacheRowsFromResult(result, bKeepCached)
    local rows = {}
    if ( !istable(result) ) then return rows end

    for i = 1, #result do
        local row = result[i]
        local id = tonumber(row.id)
        if ( id ) then
            local cached = bKeepCached and marauth.item.row.cache[id] or cacheRowFromDB(row)
            marauth.item.row.cache[id] = cached
            rows[#rows + 1] = {
                id    = id,
                class = cached.class,
                data  = cached.data,
                invID = cached.invID,
            }
        end
    end

    return rows
end

--- Returns the cached `{class, data, invID}` record for a row id, or nil.
---@realm server
---@param rowID number marauth_items.id of the row.
---@return table|nil
function marauth.item.row:Get(rowID)
    rowID = tonumber(rowID)
    if ( !rowID ) then return nil end

    local entry = self.cache[rowID]
    if ( entry and marauth.inventory and marauth.inventory.rowLocks and marauth.inventory.rowLocks[rowID] ) then return table.Copy(entry) end

    return entry
end

--- Returns just the class id for a row, or empty string when absent.
---@realm server
---@param rowID number marauth_items.id of the row.
---@return string
function marauth.item.row:GetClass(rowID)
    local entry = self:Get(rowID)
    return entry and entry.class or ""
end

--- Returns the per-instance `data` blob for a row, or an empty table when absent. Never returns nil so callers can read fields without a guard (`row:GetData(id).sourceNpc`).
---@realm server
---@param rowID number marauth_items.id of the row.
---@return table
function marauth.item.row:GetData(rowID)
    local entry = self:Get(rowID)
    return entry and istable(entry.data) and entry.data or {}
end

--- Resolves the registered item definition for a row by chasing class through the registry. Returns nil when the row is missing or its class isn't registered.
---@realm server
---@param rowID number marauth_items.id of the row.
---@return table|nil
function marauth.item.row:GetDefinition(rowID)
    local class = self:GetClass(rowID)
    if ( !isstring(class) or class == "" ) then return nil end

    return marauth.item:Get(class)
end

--- Pre-allocates the next auto-inc id. Callers are expected to follow up with `Insert`; releasing the id is harmless (gaps in AUTO_INCREMENT are fine).
---@realm server
---@return number|nil id The allocated id, or nil if the seed hasn't completed yet.
function marauth.item.row:AllocateID()
    if ( !isnumber(self.nextID) ) then
        marauth.util:PrintError("[ITEMS] AllocateID called before seed completed")
        return nil
    end

    local id = self.nextID
    self.nextID = id + 1

    return id
end

--- Synchronously fills the cache with a `(class, data)` record and defers the matching INSERT. Returns the new rowID. On rare failures the row exists in cache only and the periodic orphan-sweep on next start treats it as missing.
---@realm server
---@param class string Item class id.
---@param data? table Per-instance data blob. Defaults to an empty table.
---@param invID? number Owning inventory id. Defaults to 0 (loose).
---@return number|nil id The new row id, or nil on failure.
function marauth.item.row:Insert(class, data, invID)
    if ( !isstring(class) or class == "" ) then
        marauth.util:PrintError("[ITEMS] Insert: missing class")
        return nil
    end

    local id = self:AllocateID()
    if ( !id ) then return nil end

    local payload = istable(data) and data or {}
    local owner   = tonumber(invID) or 0

    self.cache[id] = { class = class, data = payload, invID = owner }

    marauth.database:Defer("INSERT INTO " .. marauth.database:Table("items") .. " (id, class, invID, data) VALUES (?, ?, ?, ?)", { id, class, owner, marauth.util:EncodeJSON(payload) })

    return id
end

--- Reassigns a row's owning inventory, writing only when the owner actually changes. Pass `0` for "loose": equipped/worn/world-drop rows that don't belong to any inventory's items map.
---@realm server
---@param rowID number marauth_items.id of the row.
---@param invID number Owning inventory id, or 0 for loose.
---@return boolean success
function marauth.item.row:SetOwner(rowID, invID)
    if ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[tonumber(rowID)] ) then return false end

    rowID = tonumber(rowID)
    local entry = rowID and self.cache[rowID] or nil
    if ( !entry ) then return false end

    local owner = tonumber(invID) or 0
    if ( entry.invID == owner ) then return true end

    entry.invID = owner

    marauth.database:Defer("UPDATE " .. marauth.database:Table("items") .. " SET invID = ? WHERE id = ?", { owner, rowID })

    return true
end

--- Drops the row from cache and defers the DELETE. As with `Insert`, the in-memory state is authoritative; a DELETE that fails leaves a harmless orphan in the DB.
---@realm server
---@param rowID number marauth_items.id of the row.
---@return boolean success
function marauth.item.row:Delete(rowID)
    if ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[tonumber(rowID)] ) then return false end

    rowID = tonumber(rowID)
    if ( !rowID ) then return false end

    self.cache[rowID] = nil

    marauth.database:Defer("DELETE FROM " .. marauth.database:Table("items") .. " WHERE id = ?", { rowID })

    return true
end

--- Drops a row from the cache WITHOUT issuing a DELETE. For callers that have already removed the underlying rows in bulk (e.g. `marauth.character:Delete` sweeping `WHERE invID = ?`) and only need the cache to stop reporting rows that no longer exist. Use `Delete` for the normal one-row-at-a-time path.
---@realm server
---@param rowID number marauth_items.id of the row.
---@return boolean success True when a cached entry was dropped.
function marauth.item.row:Forget(rowID)
    rowID = tonumber(rowID)
    if ( !rowID or !self.cache[rowID] ) then return false end

    self.cache[rowID] = nil

    return true
end

--- Mutates an existing row's data blob. Used by Use lifecycle / schema when extras change (durability tick, ammo decrement, etc.).
---@realm server
---@param rowID number marauth_items.id of the row.
---@param data table New per-instance data blob.
---@return boolean success
function marauth.item.row:UpdateData(rowID, data)
    if ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[tonumber(rowID)] ) then return false end

    rowID = tonumber(rowID)
    local entry = rowID and self.cache[rowID] or nil
    if ( !entry ) then return false end

    entry.data = istable(data) and data or {}

    marauth.database:Defer("UPDATE " .. marauth.database:Table("items") .. " SET data = ? WHERE id = ?", { marauth.util:EncodeJSON(entry.data), rowID })

    return true
end

--- Bulk-hydrate by id list. Used by the inventory restore path so we can pull every item row referenced by the inventory in one round trip. Calls `callback(success)` once results are merged into the cache.
---@realm server
---@param idList number[] List of marauth_items ids to hydrate.
---@param callback fun(success: boolean) Invoked once results are merged into the cache.
function marauth.item.row:HydrateMany(idList, callback)
    if ( !istable(idList) or #idList == 0 ) then
        if ( isfunction(callback) ) then callback(true) end
        return
    end

    local query = marauth.mysql:Select(marauth.database:Table("items"))
    query:Select("id")
    query:Select("class")
    query:Select("invID")
    query:Select("data")
    query:WhereIn("id", idList)

    query:Callback(function(result, status)
        if ( !status ) then
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        cacheRowsFromResult(result)

        if ( isfunction(callback) ) then callback(true) end
    end)

    query:Execute()
end

--- Recovery: pulls every `marauth_items` row whose invID matches `invID`. Used by `marauth.inventory:Restore` as a safety net: if the inventory's items JSON is empty or missing entries (e.g. a pre-fix disconnect lost the save), the back-link lets us reclaim those rows and reattach them. Equipped / worn rows are excluded by their `invID = 0` back-link.
---@realm server
---@param invID number Owning inventory id.
---@param callback fun(success: boolean, rows: table[]) Invoked with the success flag and an array of `{id, class, data, invID}` records.
---@param bKeepCached? boolean Leave rows the cache already holds untouched, for callers that only want to read a container that may be opened while the query runs.
function marauth.item.row:HydrateByInvID(invID, callback, bKeepCached)
    invID = tonumber(invID) or 0
    if ( invID <= 0 ) then
        if ( isfunction(callback) ) then callback(true, {}) end
        return
    end

    local query = marauth.mysql:Select(marauth.database:Table("items"))
    query:Select("id")
    query:Select("class")
    query:Select("invID")
    query:Select("data")
    query:Where("invID", invID)

    query:Callback(function(result, status)
        if ( !status ) then
            if ( isfunction(callback) ) then callback(false, {}) end
            return
        end

        local rows = cacheRowsFromResult(result, bKeepCached)
        if ( isfunction(callback) ) then callback(true, rows) end
    end)

    query:Execute()
end

-- Seed nextID from MAX(id). Runs once after the schema is ready.
hook.Add("OnDatabaseTablesReady", "marauth.item.row.seed", function()
    marauth.mysql:RawQuery("SELECT COALESCE(MAX(id), 0) AS maxid FROM " .. marauth.database:Table("items"), function(result, status)
        local maxID = 0
        if ( status and istable(result) and istable(result[1]) ) then
            maxID = tonumber(result[1].maxid) or 0
        end

        marauth.item.row.nextID = maxID + 1
        marauth.util:Print("[ITEMS] Seeded nextID = " .. marauth.item.row.nextID)
    end)
end)

-- ---------------------------------------------------------------------------
-- marauth.item.use: "Use" verb adapter
-- ---------------------------------------------------------------------------
-- Thin adapter over the generic `marauth.interaction` primitive. Item definitions opt into the "Use" verb by setting `actionLength` (a number or function(client), >= 0) and providing an `OnUse(player, entry, rowID)` callback; `entry` is the live items-map record `{class, x, y}` and per-instance extras live on `marauth.item.row:Get(rowID).data`. The countdown, movement / damage / death cancellation, and the pie dial all come from marauth.interaction: this file only maps a definition onto an interaction config.

local function getInventory(client)
    if ( !marauth.inventory:CanInteract(client) ) then return nil end
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return nil end

    local inventory = character.inventory
    if ( !istable(inventory) ) then return nil end

    return inventory
end

--- Maps an item's action metadata onto interaction config fields, preserving the caller's label when no displayable override exists and defaulting to cancel-on-movement.
local function applyActionMeta(config, definition)
    local meta = istable(definition) and definition.actionExtraTable or nil
    if ( !istable(meta) ) then
        config.cancelOnMovement = true
        return config
    end

    config.label = marauth.interaction:ResolveLabel(meta.ActionTimeRemainingText) or config.label
    config.color = IsColor(meta.ActionColor) and meta.ActionColor or nil
    config.cancelOnMovement = meta.CancelOnAnyMovement != false

    return config
end

--- Whether a row is tied up in an in-flight inventory exchange (a craft, a breakdown, a trade). Using an item in that window would apply its effect while `RemoveRow` refuses with BUSY, leaving the row in place to be used again.
---@realm server
---@param inventory table
---@param rowID number
---@return boolean bBusy
local function isRowBusy(inventory, rowID)
    return inventory.bAtomicExchange == true or ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[rowID] ) == true
end

--- Starts a use interaction for `client` against the item row `rowID`. Pre-empts any in-flight interaction the player has (handled by marauth.interaction). Items with `actionLength <= 0` resolve immediately. Fires `CanPlayerUseItem(client, definition, rowID)` before the interaction starts, return false (and a reason) to refuse.
---@realm server
---@param client Player
---@param rowID number marauth_items.id of the row being used.
---@return boolean ok
---@return string|nil failureCode One of `INVALID_PLAYER`, `NO_INVENTORY`, `NO_SUCH_ITEM`, `UNKNOWN_ITEM`, `NOT_USEABLE`, `ITEM_BROKEN`, `USE_BLOCKED` when ok is false.
---@return string|nil reason Denial message from `CanPlayerUseItem` when it refused.
function marauth.item.use:Begin(client, rowID)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, "INVALID_PLAYER" end

    local inventory = getInventory(client)
    if ( !inventory ) then return false, "NO_INVENTORY" end

    rowID = tonumber(rowID)
    local entry, definition = inventory:GetItem(rowID)
    if ( !istable(entry) ) then return false, "NO_SUCH_ITEM" end
    if ( !istable(definition) ) then return false, "UNKNOWN_ITEM" end
    if ( !isfunction(definition.OnUse) ) then return false, "NOT_USEABLE" end
    if ( marauth.durability:IsBroken(rowID) ) then return false, MARAUTH_INVENTORY_FAIL_ITEM_BROKEN end

    local bUseAllowed, useReason = hook.Run("CanPlayerUseItem", client, definition, rowID)
    if ( bUseAllowed == false ) then return false, "USE_BLOCKED", useReason end

    local config = {
        duration = definition.actionLength or 0,
        label    = "Using...",
        ctx      = { rowID = rowID },
        onCheck = function(player, ctx)
            local inv = getInventory(player)
            if ( inv == nil or inv:GetItem(ctx.rowID) == nil ) then return false end
            if ( isRowBusy(inv, ctx.rowID) ) then return false end

            return !marauth.durability:IsBroken(ctx.rowID)
        end,
        onComplete = function(player, ctx)
            local inv = getInventory(player)
            if ( !inv or isRowBusy(inv, ctx.rowID) ) then return end

            local liveEntry, liveDef = inv:GetItem(ctx.rowID)
            if ( !istable(liveEntry) or !istable(liveDef) or !isfunction(liveDef.OnUse) ) then return end

            local result = liveDef:OnUse(player, liveEntry, ctx.rowID)
            local bApplied = result != false
            local shouldConsume = bApplied and (liveDef.consumeOnUse != false)
            if ( shouldConsume ) then inv:RemoveRow(ctx.rowID) end

            hook.Run("OnItemUsed", player, liveDef, liveEntry, ctx.rowID, bApplied)
        end,
    }

    applyActionMeta(config, definition)

    marauth.interaction:Begin(client, config)

    return true
end

-- ---------------------------------------------------------------------------
-- marauth.item.equip: "Equip" verb adapter
-- ---------------------------------------------------------------------------
-- Gates equipment-category items behind the generic `marauth.interaction` timer so weapons / armor / misc don't snap-equip mid-fight. Apparel (clothes) bypasses this entirely and routes through `INVENTORY:Wear` directly (the inventory.wear net hook). Use and Equip share the single per-player interaction, so starting one pre-empts the other automatically.

--- Resolves an item's equip time: its `equipLength` in seconds, a `function(client)` returning seconds, or `MARAUTH_DEFAULT_EQUIP_LENGTH`.
---@realm server
---@param definition table|nil
---@return number|function
local function equipDuration(definition)
    local length = definition and definition.equipLength
    if ( isfunction(length) ) then return length end

    local explicit = tonumber(length)
    if ( explicit and explicit >= 0 ) then return explicit end

    return math.max(0, tonumber(MARAUTH_DEFAULT_EQUIP_LENGTH) or 0)
end

--- Starts an equip interaction for `client` against the item row `rowID`. Pre-empts any in-flight interaction. Items with a zero `equipLength` resolve immediately. Fires `CanPlayerEquipItem(client, definition, rowID, slotKey, miscIndex)` before the interaction starts, return false (and a reason) to refuse.
---@realm server
---@param client Player
---@param rowID number marauth_items.id of the row being equipped.
---@param slotKey string Target equipment slot key.
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@return boolean ok
---@return string|nil failureCode One of `INVALID_PLAYER`, `NO_INVENTORY`, `NO_SUCH_ITEM`, `UNKNOWN_ITEM`, `EQUIP_BLOCKED`, `ITEM_BROKEN`, `ISSUED_NO_UNEQUIP` when ok is false.
---@return string|nil reason Denial message from `CanPlayerEquipItem` when it refused.
function marauth.item.equip:Begin(client, rowID, slotKey, miscIndex)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, "INVALID_PLAYER" end

    local inventory = getInventory(client)
    if ( !inventory ) then return false, "NO_INVENTORY" end

    rowID = tonumber(rowID)
    local entry, definition = inventory:GetItem(rowID)
    if ( !istable(entry) ) then return false, "NO_SUCH_ITEM" end
    if ( !istable(definition) ) then return false, "UNKNOWN_ITEM" end
    if ( !isstring(definition.equipSlot) or definition.equipSlot != slotKey ) then return false, "EQUIP_BLOCKED" end
    if ( marauth.durability:IsBroken(rowID) ) then return false, MARAUTH_INVENTORY_FAIL_ITEM_BROKEN end

    local previousID = client:GetCharacter():GetEquipment(slotKey, miscIndex)
    if ( previousID != rowID and marauth.item.row:GetData(previousID).bIssued ) then return false, "ISSUED_NO_UNEQUIP" end

    local bEquipAllowed, equipReason = hook.Run("CanPlayerEquipItem", client, definition, rowID, slotKey, miscIndex)
    if ( bEquipAllowed == false ) then return false, "EQUIP_BLOCKED", equipReason end

    local config = {
        duration = equipDuration(definition),
        label    = "Equipping...",
        ctx      = { rowID = rowID, slotKey = slotKey, miscIndex = miscIndex },
        onCheck = function(player, ctx)
            local inv = getInventory(player)
            return inv != nil and inv:GetItem(ctx.rowID) != nil
        end,
        onComplete = function(player, ctx)
            local character = player:GetCharacter()
            local inv = getInventory(player)
            if ( !istable(character) or !inv ) then return end
            if ( !inv:Equip(character, ctx.rowID, ctx.slotKey, ctx.miscIndex) ) then return end

            if ( marauth.character and marauth.character.Save ) then
                marauth.character:Save(character)
            end
        end,
    }

    applyActionMeta(config, definition)

    marauth.interaction:Begin(client, config)

    return true
end

-- ---------------------------------------------------------------------------
-- marauth.item.issued: issuance + cleanup primitives
-- ---------------------------------------------------------------------------
--- Mints a fresh marauth_items row per issued class, stamps `data.bIssued = true` on it to prevent dropping or unequipping it, and auto-equips it into the slot the registry declares. The cleanup sweep walks equipment, apparel, and the backpack, deleting every row whose cached data carries the flag.
--
-- Shape resolution (`marauth.item.issued:Resolve`) lives in `sh_item.lua`; engine-event glue (faction / class change, OnInventoryWiped, OnCharacterInventoryLoaded, PlayerDeath, OnCharacterSpawn) lives in `hooks/sv_hooks.lua`.

-- Returns true when the row id refers to a row that was minted by the issued-items pipeline. The flag is stamped at Insert time so it survives server restarts via the marauth_items.data column.
local function isIssuedRow(rowID)
    local cached = marauth.item.row:Get(rowID)
    return istable(cached) and istable(cached.data) and cached.data.bIssued == true
end

-- Counts how many issued rows of `class` the character currently holds across the backpack, every equipment slot, and every apparel slot. Drives the idempotent top-up behaviour in `Issue`: we only mint new rows when the existing tally is below the resolved target.
local function countIssuedRowsOfClass(character, inventory, class)
    local total = 0

    if ( istable(inventory.items) ) then
        for rowID, entry in pairs(inventory.items) do
            if ( istable(entry) and entry.class == class and isIssuedRow(rowID) ) then
                total = total + 1
            end
        end
    end

    for _, _, definition, rowID in character:IterEquipment() do
        if ( istable(definition) and definition.id == class and isIssuedRow(rowID) ) then
            total = total + 1
        end
    end

    for _, definition, rowID in character:IterApparel() do
        if ( istable(definition) and definition.id == class and isIssuedRow(rowID) ) then
            total = total + 1
        end
    end

    return total
end

-- Places an already-inserted row into the right slot for what it declares. An `apparelSlot` routes through `INVENTORY:Wear`, an `equipSlot` through `INVENTORY:Equip` (with a misc-index hunt for the misc slot), and anything declaring neither stays in the backpack, where the issued flag still locks it. The declared slot is the whole test: `ITEM.category` is presentational and says nothing about what an item can do.
local function autoEquipRow(character, inventory, definition, rowID)
    if ( !istable(definition) ) then return end

    if ( isstring(definition.apparelSlot) ) then
        inventory:Wear(character, rowID, definition.apparelSlot)
        return
    end

    if ( !isstring(definition.equipSlot) ) then return end

    if ( definition.equipSlot == MARAUTH_EQUIPMENT_MISC ) then
        local miscIndex = character:GetFreeMiscIndex()
        if ( !miscIndex ) then
            marauth.util:PrintWarning("[item.issued] No free misc slot for issued class \"" .. tostring(definition.id) .. "\"")
            return
        end

        inventory:Equip(character, rowID, MARAUTH_EQUIPMENT_MISC, miscIndex)
        return
    end

    inventory:Equip(character, rowID, definition.equipSlot)
end

--- Issues every item from the character's resolved issued list. Idempotent top-up: for each `(class, targetCount)` in the resolved map, counts the rows the character already carries with that class AND the issued flag, then mints `targetCount - existing` fresh rows when the tally is short. Repeat invocations (server restart, hook fan-out, manual refresh) don't pile duplicates. Pushes a fresh inventory snapshot to the owning client when one is bound so the UI reflects the new equipment immediately rather than waiting on the change debounce.
---@realm server
---@param character Character
function marauth.item.issued:Issue(character)
    if ( !istable(character) ) then return end

    local inventory = istable(character.inventory) and character.inventory or nil
    if ( !inventory ) then return end

    self:ReconcileApparel(character)

    local desired = self:Resolve(character)
    if ( !istable(desired) ) then return end

    local bIssuedAny = false

    for class, targetCount in pairs(desired) do
        if ( !isstring(class) or class == "" ) then continue end

        targetCount = math.max(0, tonumber(targetCount) or 0)
        if ( targetCount <= 0 ) then continue end

        local definition = marauth.item:Get(class)
        if ( !istable(definition) ) then
            marauth.util:PrintWarning("[item.issued] Unknown item class \"" .. tostring(class) .. "\"")
            continue
        end

        local needed = targetCount - countIssuedRowsOfClass(character, inventory, class)
        if ( needed <= 0 ) then continue end

        for _ = 1, needed do
            if ( self:ShouldStowApparel(character) and isstring(definition.apparelSlot) and !character:GetApparel(definition.apparelSlot) ) then
                local bWorn = character:GiveItemWorn(class, definition.apparelSlot, { bIssued = true })
                bIssuedAny = bIssuedAny or bWorn
                if ( !bWorn ) then break end

                continue
            end

            local rowID = marauth.item.row:Insert(class, { bIssued = true }, inventory.id)
            if ( !rowID ) then break end

            local x, y = inventory:FindStackOrEmptyPosition(class)
            if ( !x ) then
                marauth.item.row:Delete(rowID)
                marauth.util:PrintWarning("[item.issued] No backpack space to issue \"" .. tostring(class) .. "\" to " .. tostring(character))
                break
            end

            inventory:_AttachItem(rowID, class, x, y)
            inventory:InventoryChanged()

            autoEquipRow(character, inventory, definition, rowID)
            bIssuedAny = true
        end
    end

    if ( bIssuedAny ) then
        marauth.character:Save(character)

        local owner = inventory:GetOwner()
        if ( marauth.util:IsValidPlayer(owner) ) then
            inventory:NetworkToClient(owner)
        end
    end
end

-- Asks the `CanKeepIssuedItem` listeners whether an issued row outlives a strip, counting each kept row against its class in `kept` so a listener can cap how many it lets through. Always true for a row somebody claimed, false otherwise; with no tally (`kept` nil) nothing is asked and nothing is kept.
local function claimKeepAllowance(character, rowID, kept)
    if ( !kept ) then return false end

    local class = marauth.item.row:GetClass(rowID)
    local current = kept[class] or 0
    if ( hook.Run("CanKeepIssuedItem", character, rowID, current) != true ) then return false end

    kept[class] = current + 1

    return true
end

--- Removes issued rows from the character's inventory, equipment, and apparel. Permanently deletes the underlying marauth_items rows; the bIssued flag is a one-shot identity, not a checkpoint. With `bKeepAllowed` a row a `CanKeepIssuedItem` listener vouches for is left where it is, the same allowance `Reconcile` honours, so gear a schema hands out on top of the automatic list (a requisition, a purchase) survives a role change, a return to character selection and a disconnect. Without it everything goes, which is what death wants.
---@realm server
---@param character Character
---@param bKeepAllowed? boolean Leave rows that a `CanKeepIssuedItem` listener allows.
function marauth.item.issued:RemoveAll(character, bKeepAllowed)
    if ( !istable(character) ) then return end

    character:PruneDanglingSlots()

    local inventory = istable(character.inventory) and character.inventory or nil
    local kept = bKeepAllowed and {} or nil

    local equipmentHits = {}
    for slotKey, miscIndex, _, rowID in character:IterEquipment() do
        if ( isIssuedRow(rowID) and !claimKeepAllowance(character, rowID, kept) ) then
            equipmentHits[#equipmentHits + 1] = { slotKey = slotKey, miscIndex = miscIndex, rowID = rowID }
        end
    end

    for i = 1, #equipmentHits do
        local hit = equipmentHits[i]
        character:SetEquipment(hit.slotKey, hit.miscIndex, nil)
        marauth.item.row:Delete(hit.rowID)
    end

    local apparelHits = {}
    for slotKey, _, rowID in character:IterApparel() do
        if ( isIssuedRow(rowID) and !claimKeepAllowance(character, rowID, kept) ) then
            apparelHits[#apparelHits + 1] = { slotKey = slotKey, rowID = rowID }
        end
    end

    for i = 1, #apparelHits do
        character:SetApparel(apparelHits[i].slotKey, nil)
        marauth.item.row:Delete(apparelHits[i].rowID)
    end

    if ( istable(inventory) ) then
        local toRemove = {}
        for rowID in pairs(inventory.items) do
            if ( isIssuedRow(rowID) and !claimKeepAllowance(character, rowID, kept) ) then
                toRemove[#toRemove + 1] = rowID
            end
        end

        for i = 1, #toRemove do
            inventory:_DetachItem(toRemove[i])
            marauth.item.row:Delete(toRemove[i])
        end

        if ( #toRemove > 0 ) then
            inventory:InventoryChanged()
        end
    end

    if ( #equipmentHits > 0 or #apparelHits > 0 ) then
        marauth.character:Save(character)
    end

    local client = character:GetPlayer()
    if ( marauth.util:IsValidPlayer(client) ) then
        character:ApplyLoadout()
        character:ApplyApparel()

        if ( istable(inventory) ) then
            inventory:NetworkToClient(client)
        end
    end
end

--- Convenience wipe-then-issue used by faction / class transitions so the previous role's loadout doesn't bleed into the next one. Rows a `CanKeepIssuedItem` listener still allows under the new role are carried over rather than wiped.
---@realm server
---@param character Character
function marauth.item.issued:Refresh(character)
    self:RemoveAll(character, true)
    self:Issue(character)
end

-- Collects every bIssued row the character currently holds along with enough location metadata to delete it from the right slot. Returns a flat array; ordering is unspecified.
local function gatherIssuedRows(character, inventory)
    local rows = {}

    for slotKey, miscIndex, definition, rowID in character:IterEquipment() do
        if ( !isIssuedRow(rowID) ) then continue end

        rows[#rows + 1] = {
            rowID     = rowID,
            class     = istable(definition) and definition.id or "",
            location  = miscIndex and "misc" or "equipment",
            slot      = slotKey,
            miscIndex = miscIndex,
        }
    end

    for slotKey, definition, rowID in character:IterApparel() do
        if ( !isIssuedRow(rowID) ) then continue end

        rows[#rows + 1] = {
            rowID    = rowID,
            class    = istable(definition) and definition.id or "",
            location = "apparel",
            slot     = slotKey,
        }
    end

    if ( istable(inventory) and istable(inventory.items) ) then
        for rowID, entry in pairs(inventory.items) do
            if ( istable(entry) and isIssuedRow(rowID) ) then
                rows[#rows + 1] = {
                    rowID = rowID,
                    class = entry.class,
                    location = "inventory",
                }
            end
        end
    end

    return rows
end

-- Deletes a single bIssued row using the location metadata captured by gatherIssuedRows. Mirrors the slot-clear path each location's equip/wear flow uses so the character's slot tables stay consistent.
local function deleteIssuedRow(character, inventory, row)
    if ( row.location == "equipment" ) then
        character:SetEquipment(row.slot, nil, nil)
    elseif ( row.location == "misc" ) then
        character:SetEquipment(MARAUTH_EQUIPMENT_MISC, row.miscIndex, nil)
    elseif ( row.location == "apparel" ) then
        character:SetApparel(row.slot, nil)
    elseif ( row.location == "inventory" and istable(inventory) ) then
        inventory:_DetachItem(row.rowID)
    end

    marauth.item.row:Delete(row.rowID)
end

--- Reconciles issued rows against automatic targets and explicit CanKeepIssuedItem allowances, then tops up only the automatic issue list.
---@realm server
---@param character Character
function marauth.item.issued:Reconcile(character)
    if ( !istable(character) ) then return end

    local inventory = istable(character.inventory) and character.inventory or nil
    if ( !inventory ) then return end

    character:PruneDanglingSlots()

    local desired = self:Resolve(character)
    if ( !istable(desired) ) then desired = {} end

    local rows = gatherIssuedRows(character, inventory)
    if ( #rows == 0 ) then
        self:Issue(character)
        return
    end

    local kept = {}
    local bRemovedAny = false

    for i = 1, #rows do
        local row = rows[i]
        local limit = tonumber(desired[row.class]) or 0
        local current = kept[row.class] or 0

        if ( current < limit or hook.Run("CanKeepIssuedItem", character, row.rowID, current) == true ) then
            kept[row.class] = current + 1
        else
            deleteIssuedRow(character, inventory, row)
            bRemovedAny = true
        end
    end

    if ( bRemovedAny ) then
        inventory:InventoryChanged()

        local owner = inventory:GetOwner()
        if ( marauth.util:IsValidPlayer(owner) ) then
            character:ApplyLoadout()
            character:ApplyApparel()
            inventory:NetworkToClient(owner)
        end
    end

    self:Issue(character)
end

-- ---------------------------------------------------------------------------
-- marauth.item.world: world drops (`marauth_base_item` entities)
-- ---------------------------------------------------------------------------
--- Each entity carries an entire stack's row identities and individual data so pickup preserves every instance and can restore missing rows from their mirrored data.

-- Lift slightly off the requested point so a drop on flat ground doesn't spawn the prop half-buried.
local WORLD_DROP_OFFSET = Vector(0, 0, 4)
local WORLD_DROP_LIFETIME = 3600
local WORLD_DROP_LIMIT = 10

--- Counts active dropped entities credited to the player's Steam account, with each stack occupying one slot.
---@realm server
---@param client Player Player whose active drops are counted.
---@return number count Active world drops.
function marauth.item.world:GetDropCount(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return 0 end

    local ownerID = client:SteamID64()
    local drops = self.playerDrops[ownerID]
    if ( !drops ) then return 0 end

    local count = 0
    for entity in pairs(drops) do
        if ( IsValid(entity) ) then
            count = count + 1
        else
            drops[entity] = nil
        end
    end

    if ( count == 0 ) then self.playerDrops[ownerID] = nil end

    return count
end

--- Checks whether a player has room for another active world drop.
---@realm server
---@param client Player Player attempting to drop an item.
---@return boolean bAllowed Whether another dropped entity fits within the limit.
function marauth.item.world:CanDrop(client)
    return self:GetDropCount(client) < WORLD_DROP_LIMIT
end

--- Releases the original dropper's slot when an entity is picked up, expires, or is otherwise removed.
---@realm server
---@param entity Entity Removed world drop.
function marauth.item.world:ReleaseDrop(entity)
    local ownerID = entity.itemDropOwnerID
    local drops = ownerID and self.playerDrops[ownerID]
    if ( drops ) then
        drops[entity] = nil
        if ( !next(drops) ) then self.playerDrops[ownerID] = nil end
    end

    entity.itemDropOwnerID = nil
end

--- Registers a world drop against its original Steam account and attaches idempotent removal cleanup.
---@realm server
---@param entity Entity World drop to track.
---@param owner? Player Player credited with the drop when no owner was previously recorded.
function marauth.item.world:TrackDrop(entity, owner)
    local ownerID = entity.itemDropOwnerID
    if ( !ownerID and marauth.util:IsValidPlayer(owner) ) then ownerID = owner:SteamID64() end
    if ( !ownerID ) then return end

    entity.itemDropOwnerID = ownerID
    self.playerDrops[ownerID] = self.playerDrops[ownerID] or {}
    self.playerDrops[ownerID][entity] = true

    entity:CallOnRemove("marauth.item.world.owner", function(removed)
        self:ReleaseDrop(removed)
    end)
end

--- Restores tracking for existing drops after Lua refresh without resetting their original ownership.
---@realm server
function marauth.item.world:RestoreDropOwners()
    for _, entity in ents.Iterator() do
        if ( entity:GetClass() == "marauth_base_item" ) then
            self:TrackDrop(entity, entity:GetCreator())
        end
    end
end

hook.Add("OnReloaded", "marauth.item.world.owners", function()
    marauth.item.world:RestoreDropOwners()
end)

-- Push a failed pickup back to the client through the shared inventory action-result channel.
local function reportPickupFail(client, code, reason)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local payload = {
        ok     = false,
        code   = tostring(code),
        reason = tostring(reason),
    }

    net.Start("marauth.inventory.actionResult")
        net.WriteTable(payload)
    net.Send(client)
end

--- Deletes an expired drop's loose rows and entity, allowing an in-flight pickup to finish before cleanup.
---@realm server
---@param entity Entity The expired world drop.
function marauth.item.world:Expire(entity)
    if ( !IsValid(entity) ) then return end

    local rows = entity:GetItemRows()
    local bLocked = entity.bPickupPending == true
    for _, carried in ipairs(rows) do
        if ( marauth.inventory.rowLocks[carried.id] ) then bLocked = true end
    end

    if ( bLocked ) then
        timer.Create(entity.itemExpiryTimer, 1, 1, function()
            self:Expire(entity)
        end)

        return
    end

    local class = entity:GetClass2()
    for _, carried in ipairs(rows) do
        local row = marauth.item.row:Get(carried.id)
        if ( row and row.class == class and row.invID == 0 and !row.data["transaction.inventory"] ) then
            marauth.item.row:Delete(carried.id)
        end
    end

    SafeRemoveEntity(entity)
end

--- Creates one `marauth_base_item` carrying the supplied stack, or a single row when no stack entries are supplied.
---@realm server
---@param class string Item registry id.
---@param rowID number marauth_items.id this drop represents.
---@param extras table|nil Mirror of marauth_items.data, kept on the entity so a server-restart-then-pickup path still has data even when the master row got pruned.
---@param position Vector World position for the drop.
---@param owner? Player Player credited as the spawner (logs/hooks).
---@param rows? table[] Stack entries with an id and per-instance data.
---@return Entity|nil entity Spawned entity, or nil on failure.
---@return string|nil code DROP_LIMIT when the owner's active drop limit is reached.
function marauth.item.world:Spawn(class, rowID, extras, position, owner, rows)
    if ( !isstring(class) or class == "" ) then
        marauth.util:PrintWarning("[item] World spawn: missing class")
        return nil
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then
        marauth.util:PrintWarning("[item] World spawn: unknown class \"" .. class .. "\"")
        return nil
    end

    if ( !isvector(position) ) then
        marauth.util:PrintWarning("[item] World spawn: missing position for \"" .. class .. "\"")
        return nil
    end

    if ( !self:CanDrop(owner) ) then return nil, "DROP_LIMIT" end

    local entity = ents.Create("marauth_base_item")
    if ( !IsValid(entity) ) then
        marauth.util:PrintWarning("[item] World spawn: ents.Create returned invalid entity")
        return nil
    end

    entity:SetPos(position + WORLD_DROP_OFFSET)
    entity:Spawn()
    entity:Activate()
    entity:SetItem(class, tonumber(rowID) or 0, extras, rows)

    if ( IsValid(owner) ) then
        entity:SetCreator(owner)
    end

    self:TrackDrop(entity, owner)

    entity.itemExpiryTimer = "marauth.item.world.expire." .. entity:EntIndex()

    entity:CallOnRemove("marauth.item.world.expire", function(removed)
        timer.Remove(removed.itemExpiryTimer)
    end)

    timer.Create(entity.itemExpiryTimer, WORLD_DROP_LIFETIME, 1, function()
        self:Expire(entity)
    end)

    hook.Run("OnItemDropped", owner, definition, entity:GetCount(), extras, entity)

    return entity
end

--- Atomically picks up every carried row, restoring missing rows from their individual mirrored data, and removes the entity only after commit. Refuses a drop further than 128 units from the player's shoot position, the same reach the entity menu enforces. Fires `CanPlayerPickUpItem(client, entity)` before anything moves, return false (and a reason) to refuse.
---@realm server
---@param entity Entity The `marauth_base_item` being picked up.
---@param client Player Player picking the drop up.
---@return boolean bAccepted True when pickup completed or its atomic commit is pending.
---@return string|nil code Failure code when the pickup was refused.
function marauth.item.world:PickUp(entity, client)
    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return false, interactCode end
    if ( !IsValid(entity) ) then return false, "NO_SUCH_ITEM" end
    if ( !IsValid(client) or !client:IsPlayer() ) then return false, "INVALID_PLAYER" end
    if ( entity.bPickupPending ) then return false, "BUSY" end

    local shootPos = client:GetShootPos()
    if ( shootPos:DistToSqr(entity:NearestPoint(shootPos)) > 128 * 128 ) then return false, "OUT_OF_REACH" end

    local bPickupAllowed, pickupReason = hook.Run("CanPlayerPickUpItem", client, entity)
    if ( bPickupAllowed == false ) then
        reportPickupFail(client, "PICKUP_BLOCKED", isstring(pickupReason) and pickupReason or "@item.pickup.blocked")
        return false, "PICKUP_BLOCKED"
    end

    local inventory = client:GetInventory()
    if ( !istable(inventory) ) then
        reportPickupFail(client, "NO_INVENTORY", "@item.pickup.noInventory")
        return false, "NO_INVENTORY"
    end

    local class = entity:GetClass2()
    local extras = entity:GetExtras()
    if ( entity.bCraftingStaged or (istable(extras) and extras["transaction.inventory"]) ) then
        return false, "ITEM_RESERVED"
    end

    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then
        marauth.util:PrintWarning("[item] Picking up unknown class \"" .. tostring(class) .. "\"; removing entity")
        SafeRemoveEntity(entity)
        return false, "UNKNOWN_ITEM"
    end

    local rows = entity:GetItemRows()
    local spec = {pickup = {}, give = {}}
    for _, carried in ipairs(rows) do
        local row = carried.id > 0 and marauth.item.row:Get(carried.id) or nil
        if ( row ) then
            if ( row.class != class or row.invID != 0 or row.data["transaction.inventory"] ) then return false, "ITEM_RESERVED" end

            spec.pickup[#spec.pickup + 1] = carried.id
        else
            local data = carried.data or {}
            if ( data["transaction.inventory"] or data["transaction.worldDrop"] ) then return false, "ITEM_RESERVED" end

            spec.give[#spec.give + 1] = {class = class, count = 1, data = data}
        end
    end

    entity.bPickupPending = true
    local bAccepted = true
    local failure

    inventory:Exchange(spec, function(bSuccess, _, code)
        if ( IsValid(entity) ) then entity.bPickupPending = nil end

        if ( !bSuccess ) then
            bAccepted = false
            failure = code
            reportPickupFail(client, code, code == "NO_SPACE" and "@item.pickup.noSpace" or "@item.pickup.failed")
            return
        end

        hook.Run("OnItemPickedUp", client, definition, #rows, extras, entity)
        SafeRemoveEntity(entity)
    end)

    return bAccepted, failure
end
