---@class marauth.storage
--- Server-only persistence + lifecycle for storage records. Builds on `marauth.inventory:Save/Restore` for the actual contents: the storage row only carries (type, charID, invID, data) and back-references an inventory row. Default `Resolve` for `SHARED_GLOBAL` / `SHARED_GROUP` types lazily creates a per-binding record on first access; `PRIVATE` types delegate entirely to the schema's `Resolve` override.
---@realm server
---@field sessions table Public sessions (which client has which record open) so net handlers can validate moves without re-tracing.
---@field transientSerial number Last id handed to a transient record; counts down from 0 so no database row can share it.

-- Public sessions (which client has which record open) live here so net handlers can validate moves without re-tracing.
marauth.storage.sessions = marauth.storage.sessions or {}

-- Last id handed to a transient record. Transient ids are negative, which keeps them clear of every autoincrement id the storage table will ever issue.
marauth.storage.transientSerial = marauth.storage.transientSerial or 0

-- ---------------------------------------------------------------------------
-- Hydration / boot
-- ---------------------------------------------------------------------------

--- Pulls every persisted storage row out of the DB and re-hydrates the in-memory cache. Each row's referenced inventory is restored lazily on first open via `marauth.inventory:Restore`.
---@realm server
---@param callback? function function(success, count) invoked when hydration finishes.
function marauth.storage:LoadAll(callback)
    local query = marauth.mysql:Select(marauth.database:Table("storage"))
    query:Callback(function(result, status)
        if ( status == false or !istable(result) ) then
            marauth.util:PrintWarning("[STORAGE] LoadAll: select failed")
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        local count, skipped = 0, 0
        for i = 1, #result do
            local row = result[i]
            if ( !istable(row) ) then continue end

            local record = {
                id     = tonumber(row.id) or 0,
                type   = tostring(row.type or ""),
                charID = tonumber(row.charID) or 0,
                invID  = tonumber(row.invID) or 0,
                data   = marauth.util:DecodeJSON(row.data, {}),
            }

            if ( record.id > 0 ) then
                self:RegisterRecord(record)
                count = count + 1
            else
                skipped = skipped + 1
            end
        end

        if ( skipped > 0 ) then
            marauth.util:PrintWarning(string.format("[STORAGE] skipped %d row(s) with NULL/0 id during hydrate: table likely has a broken `id` column (missing PRIMARY KEY AUTOINCREMENT). New records will be created on every claim until you drop and recreate `marauth_storage`.", skipped))
        end

        marauth.util:PrintSuccess(string.format("[STORAGE] hydrated %d record(s)", count))
        hook.Run("OnStorageRecordsLoaded")
        if ( isfunction(callback) ) then callback(true, count) end
    end)

    query:Execute()
end

-- ---------------------------------------------------------------------------
-- Record CRUD
-- ---------------------------------------------------------------------------

--- Allocates a fresh inventory and storage row for `typeID`. The inventory's grid is sized from the type definition (width/height). On success the callback receives the registered, metatable-stamped record.
---@realm server
---@param typeID string Registered storage type.
---@param charID number Owning character id (0 for unowned / shared).
---@param data? table Optional per-record data blob.
---@param callback? function function(success, record)
function marauth.storage:CreateRecord(typeID, charID, data, callback)
    local typeDef = self:GetType(typeID)
    if ( !istable(typeDef) ) then
        marauth.util:PrintWarning("[STORAGE] CreateRecord: unknown type '" .. tostring(typeID) .. "'")
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local inventory = marauth.inventory:Create({
        width  = typeDef.width,
        height = typeDef.height,
        data   = { storage = true, type = typeID },
    })

    marauth.inventory:Save(inventory, function(invOk, invResult)
        if ( !invOk ) then
            marauth.util:PrintError("[STORAGE] CreateRecord: inventory save failed")
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        local invID = inventory.id
        local recordData = istable(data) and data or {}

        local query = marauth.mysql:Insert(marauth.database:Table("storage"))
        query:Insert("type",   typeID)
        query:Insert("charID", tonumber(charID) or 0)
        query:Insert("invID",  invID)
        query:Insert("data",   marauth.util:EncodeJSON(recordData))

        query:Callback(function(insertResult, insertStatus, lastInsertID)
            if ( insertStatus == false ) then
                marauth.util:PrintError("[STORAGE] CreateRecord: storage insert failed: " .. tostring(insertResult))
                if ( isfunction(callback) ) then callback(false) end
                return
            end

            local resolvedID = tonumber(lastInsertID)
            if ( !resolvedID or resolvedID < 1 ) then
                marauth.util:PrintError("[STORAGE] CreateRecord: INSERT returned no usable id: `marauth_storage`'s `id` column is probably not INTEGER PRIMARY KEY. Drop the table and restart so it recreates cleanly.")
                if ( isfunction(callback) ) then callback(false) end
                return
            end

            local record = self:RegisterRecord({
                id     = resolvedID,
                type   = typeID,
                charID = tonumber(charID) or 0,
                invID  = invID,
                data   = recordData,
            })

            hook.Run("OnStorageRecordCreated", record)
            if ( isfunction(callback) ) then callback(true, record) end
        end)

        query:Execute()
    end)
end

--- Registers an in-memory record over an inventory that already exists, such as a living character's backpack, so it can be opened through the ordinary session pipeline and its type's `CanAccess` / `CanDeposit` / `CanWithdraw` rules. Nothing is written to the database: the record takes a negative id, is skipped by `ForEachRecord`, and is refused by every reassign, clear, delete and link, so the inventory behind it is never touched by anything but the transfers its sessions make. Drop it with `ForgetTransientRecord` when the view is done.
---@realm server
---@param typeID string Registered storage type the view follows.
---@param inventory table Live inventory the record looks onto. It must be the instance `marauth.inventory:Get` returns for its id, so opening the record never restores a second copy from the database.
---@param data? table Optional per-record data blob.
---@return table|nil record The registered record, or nil for an unknown type or an inventory that is not the registered instance.
function marauth.storage:CreateTransientRecord(typeID, inventory, data)
    if ( !istable(self:GetType(typeID)) ) then
        marauth.util:PrintWarning("[STORAGE] CreateTransientRecord: unknown type '" .. tostring(typeID) .. "'")
        return nil
    end

    if ( !istable(inventory) or !isnumber(inventory.id) or marauth.inventory:Get(inventory.id) != inventory ) then return nil end

    self.transientSerial = self.transientSerial - 1

    local record = setmetatable({
        id         = self.transientSerial,
        type       = typeID,
        charID     = 0,
        invID      = inventory.id,
        data       = istable(data) and data or {},
        bTransient = true,
    }, self.recordMeta)

    self.records[record.id] = record

    return record
end

--- Drops a transient record, closing every session still open on it first so each viewer's client lets go of the view.
---@realm server
---@param record table Record from `CreateTransientRecord`.
function marauth.storage:ForgetTransientRecord(record)
    if ( !istable(record) or !record:IsTransient() ) then return end

    local recordID = record:GetID()
    local viewers = {}
    for steamID, session in pairs(self.sessions) do
        if ( session.recordID == recordID ) then
            viewers[#viewers + 1] = steamID
        end
    end

    for i = 1, #viewers do
        local client = player.GetBySteamID64(viewers[i])
        if ( marauth.util:IsValidPlayer(client) ) then
            self:Close(client)
        else
            self.sessions[viewers[i]] = nil
        end
    end

    self.records[recordID] = nil
end

--- Persists a record's (type, charID, invID, data) to the DB. Does NOT touch the linked inventory: call `marauth.inventory:Save` separately when contents change (the inventory's own change-debounce handles that automatically).
---@realm server
---@param record table Storage record to persist.
---@param callback? function function(success) invoked after the update query resolves.
function marauth.storage:SaveRecord(record, callback)
    if ( !istable(record) or record:GetID() < 1 ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local query = marauth.mysql:Update(marauth.database:Table("storage"))
    query:Update("type",   record:GetType())
    query:Update("charID", record:GetCharID())
    query:Update("invID",  record:GetInvID())
    query:Update("data",   marauth.util:EncodeJSON(record:GetData()))
    query:Where("id", record:GetID())

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[STORAGE] SaveRecord(" .. record:GetID() .. "): " .. tostring(result))
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        if ( isfunction(callback) ) then callback(true) end
    end)

    query:Execute()
end

--- Restores the inventory referenced by a record. Cached on subsequent calls (the inventory registry keys by id). An inventory already in the registry is used whatever its id, so a transient record over a bot's in-memory bag (negative ids) opens too.
---@realm server
---@param record table Storage record whose inventory to restore.
---@param callback? function function(success, inventory) invoked with the loaded inventory.
function marauth.storage:LoadInventoryForRecord(record, callback)
    if ( !istable(record) ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local invID = record:GetInvID()
    local existing = marauth.inventory:Get(invID)
    if ( istable(existing) ) then
        if ( isfunction(callback) ) then callback(true, existing) end
        return
    end

    if ( invID < 1 ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    marauth.inventory:Restore(invID, function(success, inventoryOrErr)
        if ( !success ) then
            marauth.util:PrintError("[STORAGE] LoadInventoryForRecord(" .. record:GetID() .. "): " .. tostring(inventoryOrErr))
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        if ( isfunction(callback) ) then callback(true, inventoryOrErr) end
    end)
end

--- Whether a record is a container its named character owns outright. A private type with its own `CanAccess` hands out access by something other than ownership, as a body or a searched person does, so those never qualify.
---@realm server
---@param record table Storage record to check.
---@param charID number Character id.
---@return boolean bOwned
local function isOwnedRecord(record, charID)
    local typeDef = record:GetTypeDef()

    return record:GetCharID() == charID and istable(typeDef) and typeDef.access == MARAUTH_STORAGE_ACCESS_PRIVATE and !isfunction(typeDef.CanAccess)
end

--- Adds usable rows to a source's per-class counts, leaving out broken items because no crafting or equip path can use them.
---@realm server
---@param items table Source's class -> count map.
---@param rows table Row id -> entry carrying `class`.
local function tallyRows(items, rows)
    for rowID, entry in pairs(rows) do
        if ( !marauth.durability:IsBroken(rowID) ) then
            items[entry.class] = ( items[entry.class] or 0 ) + 1
        end
    end
end

--- Reports what a character keeps in their own private storage, for any purpose that only needs to read it. A container nobody has opened since the last restart is counted straight from its item rows rather than through `marauth.inventory:Restore`, which would register an inventory that a concurrent open could then replace with a second copy. Shared and group storage are left out, since those contents aren't the character's alone. Records of one type share a source.
---@realm server
---@param charID number Character id.
---@param callback function function(sources), each source being `{ name = string, items = { [class] = count } }`, sorted by name and holding only sources with something in them.
function marauth.storage:GetOwnedItemCounts(charID, callback)
    charID = tonumber(charID) or 0

    local records = {}
    if ( charID > 0 ) then
        self:ForEachRecord(function(record)
            records[#records + 1] = record
        end, function(record)
            return isOwnedRecord(record, charID)
        end)
    end

    local byName = {}
    local pending = #records + 1

    local function finish()
        pending = pending - 1
        if ( pending > 0 ) then return end

        local sources = {}
        for name, items in SortedPairs(byName) do
            if ( !table.IsEmpty(items) ) then
                sources[#sources + 1] = { name = name, items = items }
            end
        end

        callback(sources)
    end

    for _, record in ipairs(records) do
        local name = record:GetTypeDef().name or record:GetType()
        byName[name] = byName[name] or {}

        local inventory = marauth.inventory:Get(record:GetInvID())
        if ( istable(inventory) ) then
            tallyRows(byName[name], inventory.items)
            finish()
        else
            marauth.item.row:HydrateByInvID(record:GetInvID(), function(_, rows)
                local keyed = {}
                for _, row in ipairs(rows) do
                    keyed[row.id] = row
                end

                tallyRows(byName[name], keyed)
                finish()
            end, true)
        end
    end

    finish()
end

--- Reassigns a record's owning character. Saves to DB, refreshes any bound entities' ownership stamps, emits `OnStorageRecordReassigned`. Transient records are refused.
---@realm server
---@param record table Storage record to reassign.
---@param newCharID number New owning character id (0 to unown).
---@return boolean True if the record was reassigned.
function marauth.storage:ReassignRecord(record, newCharID)
    if ( !istable(record) or record:IsTransient() ) then return false end

    local previous = record:GetCharID()
    record.charID = tonumber(newCharID) or 0
    self:SaveRecord(record)
    self:UpdateStampsForRecord(record:GetID())
    hook.Run("OnStorageRecordReassigned", record, previous, record:GetCharID())

    return true
end

--- Wipes the contents of a record's inventory without deleting either the inventory row or the storage record itself. Drives the optional BMRP `LOCKERS_WIPE_ON_CYCLE` config. Transient records are refused, because the inventory behind one belongs to somebody else.
---@realm server
---@param record table Storage record whose inventory contents to wipe.
---@return boolean True if the wipe was dispatched.
function marauth.storage:ClearRecord(record)
    if ( !istable(record) or record:IsTransient() ) then return false end

    self:LoadInventoryForRecord(record, function(success, inventory)
        if ( !success or !istable(inventory) ) then return end

        inventory:Wipe(nil)
    end)

    return true
end

--- Permanently destroys a record: wipes contents, removes its linked inventory row (if no other record points at it), and deletes the storage row. Transient records are refused; drop them with `ForgetTransientRecord`.
---@realm server
---@param record table Storage record to delete.
---@param callback? function function(success) invoked after the delete query resolves.
function marauth.storage:DeleteRecord(record, callback)
    if ( !istable(record) or record:IsTransient() ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local recordID = record:GetID()
    local invID    = record:GetInvID()

    for key, attachedID in pairs(self.bindingRecord) do
        if ( attachedID == recordID ) then
            self.bindingRecord[key] = nil
        end
    end

    for steamID, session in pairs(self.sessions) do
        if ( session.recordID == recordID ) then
            self.sessions[steamID] = nil
        end
    end

    self:ClearRecord(record)

    local stillReferenced = false
    for _, other in pairs(self.records) do
        if ( other:GetID() != recordID and other:GetInvID() == invID ) then
            stillReferenced = true
            break
        end
    end

    if ( !stillReferenced and invID > 0 ) then
        local delInv = marauth.mysql:Delete(marauth.database:Table("inventories"))
        delInv:Where("id", invID)
        delInv:Execute()
    end

    local delStorage = marauth.mysql:Delete(marauth.database:Table("storage"))
    delStorage:Where("id", recordID)

    delStorage:Callback(function(_, status)
        if ( status == false ) then
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        self.records[recordID] = nil
        hook.Run("OnStorageRecordDeleted", recordID)
        if ( isfunction(callback) ) then callback(true) end
    end)

    delStorage:Execute()
end

--- Links B's underlying inventory onto A's so both records share contents. The previously referenced inventory of B is left untouched on disk (zero-row records eventually get pruned by the recovery sweep); the records-table is updated in memory + DB.
---@realm server
---@param recordA table Record providing the shared inventory.
---@param recordB table Record to repoint at A's inventory.
---@return boolean True if the records were linked.
function marauth.storage:LinkRecords(recordA, recordB)
    if ( !istable(recordA) or !istable(recordB) ) then return false end
    if ( recordA:IsTransient() or recordB:IsTransient() ) then return false end
    if ( recordA:GetID() == recordB:GetID() ) then return false end

    local sharedInvID = recordA:GetInvID()
    if ( sharedInvID < 1 ) then return false end

    recordB.invID = sharedInvID
    self:SaveRecord(recordB)
    hook.Run("OnStorageRecordLinked", recordA, recordB)

    return true
end

-- ---------------------------------------------------------------------------
-- Binding resolution
-- ---------------------------------------------------------------------------

--- Refreshes the NW2 ownership stamp on the entity bound to `bindingKey`. Reads the currently-attached record (if any) and exposes `charID` + `charName` so client-side nameplates can render "Yours" / character name / "Available" without round-tripping for every viewer.
---@realm server
---@param bindingKey string Binding key whose entity stamp to refresh.
function marauth.storage:UpdateEntityStamp(bindingKey)
    local binding = self.bindings[bindingKey]
    if ( !istable(binding) or !IsValid(binding.entity) ) then return end

    local recordID = self.bindingRecord[bindingKey]
    local record   = recordID and self:GetRecord(recordID) or nil

    if ( !istable(record) or record:GetCharID() == 0 ) then
        binding.entity:SetNW2Int("marauth.storage.charID", 0)
        binding.entity:SetNW2String("marauth.storage.charName", "")
        return
    end

    local charID = record:GetCharID()
    local name   = ""
    local cached = marauth.character.stored[charID]
    if ( istable(cached) and isfunction(cached.GetName) ) then
        name = cached:GetName() or ""
    end

    binding.entity:SetNW2Int("marauth.storage.charID", charID)
    binding.entity:SetNW2String("marauth.storage.charName", name)
end

--- Walks every binding currently attached to `recordID` and re-runs `UpdateEntityStamp`. Used by reassign / link / DB hydrate paths where one record may surface in multiple bindings.
---@realm server
---@param recordID number Storage record id whose bindings to re-stamp.
function marauth.storage:UpdateStampsForRecord(recordID)
    if ( !isnumber(recordID) ) then return end

    for key, attachedID in pairs(self.bindingRecord) do
        if ( attachedID == recordID ) then
            self:UpdateEntityStamp(key)
        end
    end
end

--- Attaches a record to a binding key. The binding's next `Resolve` returns this record. Idempotent.
---@realm server
---@param record table Storage record to attach.
---@param bindingKey string Binding key to attach the record to.
---@return boolean True if the record was attached.
function marauth.storage:AttachRecordToBinding(record, bindingKey)
    if ( !istable(record) or !isstring(bindingKey) or bindingKey == "" ) then return false end

    self.bindingRecord[bindingKey] = record:GetID()
    self:UpdateEntityStamp(bindingKey)
    hook.Run("OnStorageBindingAttached", bindingKey, record)

    return true
end

--- Removes a binding's current attachment. The record itself is untouched.
---@realm server
---@param bindingKey string Binding key to detach.
---@return boolean True if an attachment was removed.
function marauth.storage:DetachRecordFromBinding(bindingKey)
    if ( !isstring(bindingKey) ) then return false end

    local previousID = self.bindingRecord[bindingKey]
    if ( !previousID ) then return false end

    self.bindingRecord[bindingKey] = nil
    self:UpdateEntityStamp(bindingKey)
    hook.Run("OnStorageBindingDetached", bindingKey, marauth.storage:GetRecord(previousID))

    return true
end

--- Returns the record visible to `client` through binding `bindingKey`. Walks (in order): an explicit attachment, the type's `Resolve` override, and finally the default behaviour for SHARED_* types (auto-create one shared record per binding on first hit).
---@realm server
---@param bindingKey string Binding key to resolve.
---@param client Player Player requesting access.
---@param callback? function function(record|nil, refusal|nil) invoked with the resolved record; a type's `Resolve` may pass a player-facing refusal as the second argument when it turns the caller away.
function marauth.storage:ResolveRecordForBinding(bindingKey, client, callback)
    if ( !isstring(bindingKey) ) then
        if ( isfunction(callback) ) then callback(nil) end
        return
    end

    local binding = self.bindings[bindingKey]
    if ( !istable(binding) ) then
        if ( isfunction(callback) ) then callback(nil) end
        return
    end

    local attachedID = self.bindingRecord[bindingKey]
    if ( attachedID ) then
        local record = self:GetRecord(attachedID)
        if ( istable(record) ) then
            if ( isfunction(callback) ) then callback(record) end
            return
        end

        self.bindingRecord[bindingKey] = nil
    end

    local typeDef = self:GetType(binding.type)
    if ( !istable(typeDef) ) then
        marauth.util:PrintWarning("[STORAGE] ResolveRecordForBinding: binding " .. bindingKey .. " has unknown type " .. tostring(binding.type))
        if ( isfunction(callback) ) then callback(nil) end
        return
    end

    if ( isfunction(typeDef.Resolve) ) then
        return typeDef.Resolve(self, bindingKey, client, callback)
    end

    if ( typeDef.access != MARAUTH_STORAGE_ACCESS_PRIVATE ) then
        self:CreateRecord(binding.type, 0, { bindingKey = bindingKey, groupKey = binding.groupKey }, function(ok, record)
            if ( !ok or !istable(record) ) then
                if ( isfunction(callback) ) then callback(nil) end
                return
            end

            local raced = self.bindingRecord[bindingKey] and self:GetRecord(self.bindingRecord[bindingKey]) or nil
            if ( istable(raced) ) then
                if ( isfunction(callback) ) then callback(raced) end
                return
            end

            self:AttachRecordToBinding(record, bindingKey)
            if ( isfunction(callback) ) then callback(record) end
        end)

        return
    end

    if ( isfunction(callback) ) then callback(nil) end
end

-- ---------------------------------------------------------------------------
-- Entity binding (Vec3 + targetname): run on InitPostEntity
-- ---------------------------------------------------------------------------

--- Builds the canonical binding key for a (map, position) entry. Schema overrides win; otherwise we derive a stable string from rounded coordinates.
---@realm server
---@param mapName string Map the entry belongs to.
---@param position Vector World position of the binding.
---@return string The derived binding key.
function marauth.storage:DeriveBindingKey(mapName, position)
    return string.format("%s|%d,%d,%d", mapName,
        math.Round(position.x),
        math.Round(position.y),
        math.Round(position.z))
end

--- Walks the current map's binding list, locates each entry's nearest matching entity, stamps it with the binding key, and registers the binding internally. Also runs a targetname-prefix sweep (`marauth_storage_<typeID>` / `marauth_storage_<typeID>_<groupKey>`) as a fallback. Idempotent: safe to call on map reset.
---@realm server
---@param mapName? string Map to bind; defaults to the current map.
function marauth.storage:BindEntitiesForMap(mapName)
    if ( !isstring(mapName) or mapName == "" ) then
        mapName = game.GetMap()
    end

    local list = self.entityBindings[mapName] or {}

    marauth.util:Print(string.format("[STORAGE] BindEntitiesForMap(%s): %d entries to process", mapName, #list))

    local bound, skipped = 0, 0
    for i = 1, #list do
        local entry = list[i]
        local nearest, dist = self:FindNearestEntity(entry.pos, entry.class)
        if ( !IsValid(nearest) ) then
            marauth.util:PrintWarning(string.format(
                "[STORAGE] No matching entity within %d units of %s (binding skipped)",
                MARAUTH_STORAGE_BINDING_TOLERANCE, tostring(entry.pos)))
            skipped = skipped + 1
            continue
        end

        if ( dist > MARAUTH_STORAGE_BINDING_TOLERANCE ) then
            marauth.util:PrintWarning(string.format(
                "[STORAGE] Nearest %s at %s is %d units from %s (above tolerance %d, binding skipped)",
                nearest:GetClass(), tostring(nearest:GetPos()), math.Round(dist), tostring(entry.pos), MARAUTH_STORAGE_BINDING_TOLERANCE))
            skipped = skipped + 1
            continue
        end

        local key = entry.key or self:DeriveBindingKey(mapName, entry.pos)
        if ( self:BindEntityToKey(nearest, key, entry.type, entry.groupKey) ) then
            bound = bound + 1
        end
    end

    for _, entity in ipairs(ents.GetAll()) do
        local targetName = entity:GetName()
        if ( !isstring(targetName) or !string.StartsWith(targetName, "marauth_storage_") ) then continue end
        if ( self:GetEntityBindingKey(entity) != nil ) then continue end

        local suffix = string.sub(targetName, #"marauth_storage_" + 1)
        local typeID, groupKey = suffix:match("^([^_]+)_?(.*)$")
        if ( !typeID or !self:GetType(typeID) ) then continue end

        local key = "targetname|" .. targetName .. "|" .. entity:MapCreationID()
        if ( self:BindEntityToKey(entity, key, typeID, groupKey or "") ) then
            bound = bound + 1
        end
    end

    marauth.util:PrintSuccess(string.format("[STORAGE] BindEntitiesForMap(%s) done: %d bound, %d skipped", mapName, bound, skipped))
end

--- Default door classnames the binding sweep considers when no `class` is provided. Covers both brush-based and prop-based rotating doors HL2 maps ship.
---@realm server
MARAUTH_STORAGE_DEFAULT_CLASSES = MARAUTH_STORAGE_DEFAULT_CLASSES or {
    "prop_door_rotating",
    "func_door_rotating",
    "func_door",
}

--- Returns the closest entity of class `className` to `position`. `className` may be a string (single class) or a table (any of). Returns nil + math.huge when nothing matches.
---@realm server
---@param position Vector Position to search around.
---@param className? string|table Single class or list of classes; defaults to `MARAUTH_STORAGE_DEFAULT_CLASSES`.
---@return Entity|nil entity Closest matching entity, or nil.
---@return number distance Distance to that entity, or math.huge.
function marauth.storage:FindNearestEntity(position, className)
    local classes

    if ( istable(className) ) then
        classes = className
    elseif ( isstring(className) ) then
        classes = { className }
    else
        classes = MARAUTH_STORAGE_DEFAULT_CLASSES
    end

    local bestEntity, bestDist = nil, math.huge
    for i = 1, #classes do
        for _, entity in ipairs(ents.FindByClass(classes[i])) do
            if ( !IsValid(entity) ) then continue end

            local dist = entity:GetPos():Distance(position)
            if ( dist < bestDist ) then
                bestEntity, bestDist = entity, dist
            end
        end
    end

    return bestEntity, bestDist
end

--- Stamps `entity` with the NW2 binding key and records the binding internally. Subsequent `GetEntityBindingKey` / `ResolveRecordForBinding` calls operate against this binding.
---@realm server
---@param entity Entity Entity to bind.
---@param bindingKey string Binding key to stamp onto the entity.
---@param typeID string Registered storage type for this binding.
---@param groupKey? string Optional grouping key for shared-group types.
---@return boolean True if the binding was registered.
function marauth.storage:BindEntityToKey(entity, bindingKey, typeID, groupKey)
    if ( !IsValid(entity) or !isstring(bindingKey) ) then return false end
    if ( !self:GetType(typeID) ) then return false end

    entity:SetNW2String(MARAUTH_STORAGE_BINDING_NWKEY, bindingKey)
    entity:SetNW2String("marauth.storage.type", typeID)
    entity:SetNW2Bool("marauth.storage.bound", true)

    self.bindings[bindingKey] = {
        key      = bindingKey,
        type     = typeID,
        groupKey = isstring(groupKey) and groupKey or "",
        entity   = entity,
        pos      = entity:GetPos(),
    }

    self:UpdateEntityStamp(bindingKey)

    hook.Run("OnStorageBindingRegistered", bindingKey, self.bindings[bindingKey])

    return true
end

-- ---------------------------------------------------------------------------
-- Use entrypoint + session lifecycle
-- ---------------------------------------------------------------------------

--- Opens `record` for `client`. Caches the session, ensures the inventory is loaded, networks a snapshot down. The actual UI flip is driven on the client by `storage.opened`.
---@realm server
---@param client Player Player opening the record.
---@param record table Storage record to open.
---@param opts? table Options table; `opts.admin = true` bypasses the access check, and `opts.entity` names the world entity the record was reached through, which then anchors the session's range check.
---@return boolean ok False on a synchronous validation/access failure.
---@return string? code Failure code ("INVALID" / "ACCESS") when ok is false.
function marauth.storage:Open(client, record, opts)
    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return false, interactCode end
    if ( !marauth.util:IsValidPlayer(client) or !istable(record) ) then return false, "INVALID" end

    local bAdmin = istable(opts) and opts.admin == true
    if ( !bAdmin and !self:CanAccess(client, record) ) then return false, "ACCESS" end

    self:LoadInventoryForRecord(record, function(success, inventory)
        if ( !marauth.inventory:CanInteract(client) ) then return end

        if ( !success or !istable(inventory) ) then
            net.Start("marauth.storage.opened")
                net.WriteBool(false)
            net.Send(client)

            return
        end

        self.sessions[client:SteamID64()] = {
            recordID = record:GetID(),
            invID    = inventory.id,
            admin    = bAdmin,
            entity   = istable(opts) and IsValid(opts.entity) and opts.entity or nil,
            since    = CurTime(),
        }

        net.Start("marauth.storage.opened")
            net.WriteBool(true)
            net.WriteInt(record:GetID(), 32)
            net.WriteInt(inventory.id, 32)
            net.WriteString(record:GetType())
            net.WriteString(record:GetTitle())
            net.WriteInt(record:GetCharID(), 32)
            net.WriteBool(bAdmin)
            net.WriteBool(self:GetSlotMaps(record) != nil)
        net.Send(client)

        self:SyncSession(client, inventory, true)

        hook.Run("OnStorageOpened", client, record, inventory)
    end)

    return true
end

--- Closes any open session for `client`.
---@realm server
---@param client Player Player whose session to close.
function marauth.storage:Close(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local key = client:SteamID64()
    local session = self.sessions[key]
    if ( !istable(session) ) then return end

    self.sessions[key] = nil

    local record = self:GetRecord(session.recordID)

    local payload = { recordID = session.recordID }

    net.Start("marauth.storage.closed")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnStorageClosed", client, record)
end

--- Returns the world entity a record is currently attached to, or nil when the record has no live binding. A record reached through something other than a prop - a group's shared storage, say - legitimately has none.
---@realm server
---@param record table Record to resolve.
---@return Entity|nil entity The bound entity, when one exists and is still alive.
function marauth.storage:GetRecordEntity(record)
    if ( !istable(record) ) then return nil end

    local recordID = record:GetID()

    for key, binding in pairs(self.bindings) do
        if ( self.bindingRecord[key] == recordID and IsValid(binding.entity) ) then
            return binding.entity
        end
    end

    return nil
end

--- Whether `client` is still close enough to keep operating `record`. The entity the session was opened through wins, because a per-character record reached through a shared access point (every mailbox opens the caller's own storage) is attached to none of them. Otherwise the record's bound entity is used, and a record with neither is always in range, since there is nothing to stand next to.
---@realm server
---@param client Player Player to measure.
---@param record table Record they have open.
---@param session? table The session being checked.
---@return boolean bInRange
function marauth.storage:IsInSessionRange(client, record, session)
    local entity = istable(session) and IsValid(session.entity) and session.entity or self:GetRecordEntity(record)
    if ( !IsValid(entity) ) then return true end

    return client:EyePos():Distance(entity:GetPos()) <= MARAUTH_STORAGE_TRACE_DISTANCE * MARAUTH_STORAGE_SESSION_SLACK
end

--- Returns the live session for `client`, or nil. The lookup re-validates the access policy (so a record reassigned mid-view drops out cleanly) and the player's distance to the container. The distance half matters because `storage.open` was the only place range was ever checked: every mutating handler afterwards trusted the session alone, so a player could open a container, walk to the far side of the map, and keep moving items in and out of it from anywhere. Staff sessions are exempt, since observing a container from a distance is the point of the admin view.
---@realm server
---@param client Player Player whose session to fetch.
---@return table|nil session The live session, or nil if none/access revoked/out of range.
---@return table? record The record bound to the session, when present.
function marauth.storage:GetSession(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end

    local session = self.sessions[client:SteamID64()]
    if ( !istable(session) ) then return nil end

    if ( !marauth.inventory:CanInteract(client) ) then
        self:Close(client)
        return nil
    end

    local record = self:GetRecord(session.recordID)
    if ( !istable(record) ) then
        self.sessions[client:SteamID64()] = nil
        return nil
    end

    if ( !session.admin and !self:CanAccess(client, record) ) then
        self.sessions[client:SteamID64()] = nil
        return nil
    end

    if ( !session.admin and !self:IsInSessionRange(client, record, session) ) then
        self:Close(client)
        return nil
    end

    return session, record
end

--- Returns the `{ equipment, apparel }` maps of a container whose type exposes `GetSlots`, such as a body, so a viewer can draw its slots.
---@realm server
---@param record? table Storage record.
---@return table|nil slots Nil when the container has no character slots.
function marauth.storage:GetSlotMaps(record)
    local typeDef = istable(record) and record:GetTypeDef() or nil
    local slots = istable(typeDef) and isfunction(typeDef.GetSlots) and typeDef.GetSlots(record) or nil

    return istable(slots) and slots or nil
end

--- Sends the open container to the client viewing it. The session remembers what that client was last sent, so only the rows that differ travel.
---@realm server
---@param client Player Player with an open session.
---@param inventory table Inventory behind the container.
---@param bFull? boolean Send everything instead of only what changed.
function marauth.storage:SyncSession(client, inventory, bFull)
    local session = self.sessions[client:SteamID64()]
    if ( !session or session.invID != inventory.id ) then return end

    if ( !session.mirror ) then
        session.mirror = { revision = 0 }
        bFull = true
    end

    local slots = self:GetSlotMaps(self:GetRecord(session.recordID)) or {}

    inventory:SendChanges(client, "marauth.storage.sync", session.mirror, slots.equipment or {}, slots.apparel or {}, bFull)
end

--- Pushes the changes of `inventory` to every client whose session points at it. Called by the inventory change-debounce path so container moves fan out to all openers (linked storages).
---@realm server
---@param inventory table Inventory that changed.
function marauth.storage:BroadcastInventoryUpdate(inventory)
    if ( !istable(inventory) ) then return end

    local invID = inventory.id
    if ( !invID ) then return end

    for steamID, session in pairs(self.sessions) do
        if ( session.invID != invID ) then continue end

        local client = player.GetBySteamID64(steamID)
        if ( marauth.util:IsValidPlayer(client) ) then
            self:SyncSession(client, inventory)
        end
    end
end
