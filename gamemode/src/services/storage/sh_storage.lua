---@class marauth.storage
--- Persistent container registry. A "storage" is a saved inventory whose contents are addressed through a registered type id plus optional entity bindings (map entities tagged with `marauth.storage:RegisterEntityBinding`). The framework owns persistence, access enforcement, networking, and the open/close lifecycle; ownership policy (per-character allocation, rotation, pooling) is delegated to schemas via `typeDef.Resolve`. Multiple storage records MAY share an `invID`: `marauth.storage:LinkRecords` collapses two records onto a single inventory so distinct entities (footlocker + dumpster) behave as one container ("ender-chest pairing").
---@field types table Type registry: typeID -> definition table.
---@field records table In-memory record cache: recordID -> record table.
---@field bindings table bindingKey -> binding definition table.
---@field bindingRecord table bindingKey -> attached recordID.
---@field entityBindings table Per-map binding lists, written by `RegisterEntityBinding` and consumed on `InitPostEntity`.
---@field recordMeta table Metatable stamped onto every record returned by the storage API.
marauth.storage = marauth.storage or {}

-- Type registry: typeID -> definition table.
marauth.storage.types = marauth.storage.types or {}

-- In-memory record cache: recordID -> record table. The server hydrates this from DB on `OnDatabaseTablesReady`; the client receives per-record snapshots through `storage.opened` / `storage.sync`.
marauth.storage.records = marauth.storage.records or {}

-- bindingKey -> binding definition table. A binding is a *definition* (where in the world a storage type can manifest); it becomes a record when a type's `Resolve` returns one for the requester.
marauth.storage.bindings = marauth.storage.bindings or {}

-- bindingKey -> attached recordID. Each binding can hold at most one record; a single record may be attached to many bindings (linking).
marauth.storage.bindingRecord = marauth.storage.bindingRecord or {}

-- Per-map binding lists, written by `RegisterEntityBinding` and consumed on `InitPostEntity`.
marauth.storage.entityBindings = marauth.storage.entityBindings or {}

-- Record metatable. Records returned by any storage API carry this.
marauth.storage.recordMeta = marauth.storage.recordMeta or {}
marauth.storage.recordMeta.__index = marauth.storage.recordMeta

-- ---------------------------------------------------------------------------
-- Access constants
-- ---------------------------------------------------------------------------

MARAUTH_STORAGE_ACCESS_PRIVATE       = "private"
MARAUTH_STORAGE_ACCESS_SHARED_GLOBAL = "shared_global"
MARAUTH_STORAGE_ACCESS_SHARED_GROUP  = "shared_group"

-- Tolerance (units) used by `RegisterEntityBinding` when matching a Vec3 to the nearest world entity on `InitPostEntity`. Above this the binding is logged and skipped.
MARAUTH_STORAGE_BINDING_TOLERANCE = MARAUTH_STORAGE_BINDING_TOLERANCE or 24

-- Maximum distance (units) the local player's eye trace looks for a storage entity before the inventory tab gives up and falls back to the inspect panel.
MARAUTH_STORAGE_TRACE_DISTANCE = MARAUTH_STORAGE_TRACE_DISTANCE or 96

-- Multiplier applied to the trace distance when re-checking an already-open session. Looser than the reach that opened it, so ordinary shuffling in front of a container never closes the panel underneath the player, but still bounded so the session cannot follow them across the map.
MARAUTH_STORAGE_SESSION_SLACK = MARAUTH_STORAGE_SESSION_SLACK or 2

-- NW2String key written onto each bound entity so client + nameplate code can resolve it back to its binding without iterating the table.
MARAUTH_STORAGE_BINDING_NWKEY = "marauth.storage.binding"

-- ---------------------------------------------------------------------------
-- Type registry
-- ---------------------------------------------------------------------------

--- Register a storage type. Subsequent calls with the same id replace the existing definition in place so live reloads work. The `def` table accepts: `name` string (human label used for nameplate fallback); `title` string (header rendered above the container grid); `width`/`height` number (grid size, defaults to MARAUTH_INVENTORY_DEFAULT_*); `access` string (one of the `MARAUTH_STORAGE_ACCESS_*` constants; see `CanSort` for what a private type gains); `CanAccess` function(client, record)|nil (overrides the enum when present); `CanDeposit` function(client, record, rowID, definition)|nil (return false, optionally with a player-facing reason, to refuse a `toContainer` transfer of that item, and a type that never takes deposits can ignore the item arguments; see `CanDepositItem` for the client-side call); `CanWithdraw` function(client, record, rowID, definition)|nil (the same for a `toBackpack` transfer out of the record; see `CanWithdrawItem`); `GetSlots` function(record)|nil (server: for a container that also has character slots, such as a searched person or a body, returns `{ equipment, apparel }` shaped like `character.equipment` and `character.apparel`); `ReleaseSlot` function(client, record, slotKind, slotKey, miscIndex)|nil (server: lets go of the row in that `"equipment"` or `"apparel"` slot, leaving it loose for `TakeSlot` to place, and returns false plus an optional code and reason to refuse); `Resolve` function(storage, bindingKey, client, callback) (overrides default binding-to-record resolution; calls back with the record, or with nil plus an optional player-facing refusal); `nameplate` function(record, client)|nil (returns the world label string).
---@realm shared
---@param id string Stable identifier persisted in `marauth_storage.type` (e.g. `"locker_personal"`).
---@param def table Storage type definition table (see summary for accepted fields).
function marauth.storage:RegisterType(id, def)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[STORAGE] RegisterType requires a non-empty id")
        return
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("[STORAGE] RegisterType '" .. id .. "' definition must be a table")
        return
    end

    def.id     = id
    def.name   = isstring(def.name)  and def.name  or id
    def.title  = isstring(def.title) and def.title or def.name
    def.width  = tonumber(def.width)  or MARAUTH_INVENTORY_DEFAULT_WIDTH
    def.height = tonumber(def.height) or MARAUTH_INVENTORY_DEFAULT_HEIGHT
    def.access = isstring(def.access) and def.access or MARAUTH_STORAGE_ACCESS_SHARED_GLOBAL

    self.types[id] = def
end

--- Returns the type definition for `id`, or nil when unknown.
---@realm shared
---@param id string Registered storage type id.
---@return table|nil def The type definition, or nil when unknown.
function marauth.storage:GetType(id)
    if ( !isstring(id) ) then return nil end

    return self.types[id]
end

--- Iterator over every registered type. Use with generic `for`.
---@realm shared
---@return table types The typeID -> definition registry table.
function marauth.storage:GetAllTypes()
    return self.types
end

-- ---------------------------------------------------------------------------
-- Record metatable
-- ---------------------------------------------------------------------------

---@class marauth.storage.record
--- Persisted storage record. Carries `marauth.storage.recordMeta` and is returned by the storage record API.
local RECORD = marauth.storage.recordMeta

--- Returns this record's numeric id (0 when unset).
---@realm shared
---@return number id
function RECORD:GetID()      return tonumber(self.id) or 0 end

--- Returns this record's storage type id ("" when unset).
---@realm shared
---@return string type
function RECORD:GetType()    return tostring(self.type or "") end

--- Returns the owner character id (0 when unowned).
---@realm shared
---@return number charID
function RECORD:GetCharID()  return tonumber(self.charID) or 0 end

--- Returns the backing inventory id (0 when unset).
---@realm shared
---@return number invID
function RECORD:GetInvID()   return tonumber(self.invID) or 0 end

--- Returns this record's free-form data table (a fresh empty table when absent).
---@realm shared
---@return table data
function RECORD:GetData()    return istable(self.data) and self.data or {} end

--- Returns whether this record is a temporary view from `CreateTransientRecord` rather than a saved container.
---@realm shared
---@return boolean bTransient
function RECORD:IsTransient() return self.bTransient == true end

--- Returns the storage type definition for this record, or nil when its type is unknown.
---@realm shared
---@return table|nil typeDef
function RECORD:GetTypeDef()
    return marauth.storage:GetType(self:GetType())
end

--- Returns the display title for this record (data override, then type title, then type name): a phrase reference or text the client translates and letterspaces.
---@realm shared
---@return string title
function RECORD:GetTitle()
    local typeDef = self:GetTypeDef()
    if ( !istable(typeDef) ) then return "@storage.title" end

    local data = self:GetData()
    if ( isstring(data.title) and data.title != "" ) then return data.title end

    return typeDef.title or typeDef.name or "@storage.title"
end

--- Returns the inventory backing this record, or nil when it has no valid inventory id.
---@realm shared
---@return table|nil inventory
function RECORD:GetInventory()
    local invID = self:GetInvID()
    if ( invID < 1 ) then return nil end

    if ( marauth.inventory.Get ) then
        return marauth.inventory:Get(invID)
    end

    return nil
end

--- Returns the player currently embodying this record's owner character, if any.
---@realm shared
---@return Player|nil owner
function RECORD:GetOwner()
    local charID = self:GetCharID()
    if ( charID == 0 ) then return nil end

    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( istable(character) and ( tonumber(character.id) or 0 ) == charID ) then
            return client
        end
    end

    return nil
end

function RECORD:__tostring()
    return string.format("Storage [%d][%s][char=%d][inv=%d]",
        self:GetID(), self:GetType(), self:GetCharID(), self:GetInvID())
end

-- ---------------------------------------------------------------------------
-- Record cache (shared shape, server hydrates, client receives via net)
-- ---------------------------------------------------------------------------

--- Returns the cached record with id `recordID`, or nil.
---@realm shared
---@param recordID number Record id to look up.
---@return table|nil record
function marauth.storage:GetRecord(recordID)
    recordID = tonumber(recordID)
    if ( !recordID ) then return nil end

    return self.records[recordID]
end

--- Inserts / replaces a record in the cache and re-stamps the metatable. Returns the registered record.
---@realm shared
---@param record table Record table carrying at least a positive numeric `id`.
---@return table|nil record The registered record, or nil when the input was invalid.
function marauth.storage:RegisterRecord(record)
    if ( !istable(record) ) then return nil end

    local id = tonumber(record.id)
    if ( !id or id < 1 ) then return nil end

    setmetatable(record, self.recordMeta)
    if ( !istable(record.data) ) then record.data = {} end
    self.records[id] = record

    return record
end

--- Walks every cached record matching `predicate(record)` (or every record when predicate is nil) and feeds each to `callback`. Convenience for admin/iteration code. Transient records are skipped, since they are views onto other inventories rather than containers anyone owns.
---@realm shared
---@param callback function Invoked as `callback(record)` for each matching record.
---@param predicate? function Optional filter `predicate(record) -> boolean`; when omitted every record passes.
function marauth.storage:ForEachRecord(callback, predicate)
    if ( !isfunction(callback) ) then return end

    for _, record in pairs(self.records) do
        if ( record:IsTransient() ) then continue end

        if ( !isfunction(predicate) or predicate(record) ) then
            callback(record)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Entity binding registry
-- ---------------------------------------------------------------------------

--- Register a list of bindings for a specific map. Idempotent: re-registering the same map REPLACES the prior bucket (so a `lua_reload` doesn't append duplicates). Each entry should carry: `pos` Vector (world position used to locate the nearest matching entity within `MARAUTH_STORAGE_BINDING_TOLERANCE`); `class` string|table|nil (required entity classname or list of classnames, default `MARAUTH_STORAGE_DEFAULT_CLASSES`); `type` string (registered storage type id); `groupKey` string|nil (opaque label used to cluster bindings); `key` string|nil (explicit bindingKey override, auto-derived from map + position when omitted).
---@realm shared
---@param mapName string Map name the bindings belong to.
---@param list table List of binding entry tables (see summary for entry fields).
function marauth.storage:RegisterEntityBinding(mapName, list)
    if ( !isstring(mapName) or mapName == "" ) then return end
    if ( !istable(list) ) then return end

    local bucket = {}
    self.entityBindings[mapName] = bucket

    for i = 1, #list do
        local entry = list[i]
        if ( !istable(entry) or !isvector(entry.pos) or !isstring(entry.type) ) then continue end

        bucket[#bucket + 1] = {
            pos      = entry.pos,
            class    = (isstring(entry.class) or istable(entry.class)) and entry.class or nil,
            type     = entry.type,
            groupKey = isstring(entry.groupKey) and entry.groupKey or "",
            key      = isstring(entry.key) and entry.key or nil,
        }
    end
end

--- Returns the binding table for `key`, or nil when unknown.
---@realm shared
---@param key string Binding key to look up.
---@return table|nil binding
function marauth.storage:GetBinding(key)
    if ( !isstring(key) ) then return nil end

    return self.bindings[key]
end

--- Returns the bindingKey currently attached to `entity`, or nil. Falls back to the NW2 lookup so the call is realm-safe on the client.
---@realm shared
---@param entity Entity Entity to resolve a binding key for.
---@return string|nil bindingKey
function marauth.storage:GetEntityBindingKey(entity)
    if ( !IsValid(entity) ) then return nil end

    local key = entity:GetNW2String(MARAUTH_STORAGE_BINDING_NWKEY, "")
    if ( !isstring(key) or key == "" ) then return nil end

    return key
end

-- ---------------------------------------------------------------------------
-- Access enforcement (shared so client-side gating mirrors the server)
-- ---------------------------------------------------------------------------

--- Returns true when `client` is allowed to open `record` per the type's access policy. Delegates to `typeDef.CanAccess` when present (full override); otherwise applies the enum.
---@realm shared
---@param client Player Player requesting access.
---@param record table Storage record being checked.
---@return boolean bAllowed
function marauth.storage:CanAccess(client, record)
    if ( !marauth.inventory:CanInteract(client) ) then return false end
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !istable(record) ) then return false end

    local typeDef = self:GetType(record:GetType())
    if ( !istable(typeDef) ) then return false end

    if ( isfunction(typeDef.CanAccess) ) then
        return typeDef.CanAccess(client, record) == true
    end

    local access = typeDef.access
    local character = client:GetCharacter()
    local charID = istable(character) and ( tonumber(character.id) or 0 ) or 0

    if ( access == MARAUTH_STORAGE_ACCESS_PRIVATE ) then
        return charID > 0 and charID == record:GetCharID()
    end

    if ( access == MARAUTH_STORAGE_ACCESS_SHARED_GLOBAL ) then
        return true
    end

    if ( access == MARAUTH_STORAGE_ACCESS_SHARED_GROUP ) then
        local data = record:GetData()
        local list = istable(data.accessList) and data.accessList or {}
        for i = 1, #list do
            if ( tonumber(list[i]) == charID ) then return true end
        end

        return charID > 0 and charID == record:GetCharID()
    end

    return false
end

--- Whether `client` may sort a container: it has to be a private type, held by a record belonging to their current character. A private type with its own `CanAccess` hands out access by something other than ownership, as a body or a searched person does, so it never qualifies even when the record names the viewer. Shared so the inventory tab shows the button only where the server will honour it; on the client the arguments come from the cached session.
---@realm shared
---@param client Player Player sorting.
---@param typeID string Registered storage type id of the container.
---@param charID number Character id owning the container.
---@return boolean bAllowed
function marauth.storage:CanSort(client, typeID, charID)
    local typeDef = self:GetType(typeID)
    if ( !istable(typeDef) or typeDef.access != MARAUTH_STORAGE_ACCESS_PRIVATE or isfunction(typeDef.CanAccess) ) then return false end

    local character = client:GetCharacter()
    charID = tonumber(charID) or 0

    return istable(character) and charID > 0 and ( tonumber(character.id) or 0 ) == charID
end

--- Asks a storage type whether one item may go into a record of it, through the type's `CanDeposit`. Shared so the inventory tab can paint a refused drag red before the server refuses it; on the client `record` is the cached session from `marauth.storage.openSessions`, so a `CanDeposit` meant to run there should only read the item.
---@realm shared
---@param client Player Player depositing.
---@param typeID string Registered storage type id of the destination.
---@param record table|nil Destination record (server) or cached session (client).
---@param rowID number|nil Row id being deposited.
---@param definition table|nil Item definition of that row.
---@return boolean bAllowed
---@return string|nil reason Player-facing refusal when bAllowed is false.
function marauth.storage:CanDepositItem(client, typeID, record, rowID, definition)
    local typeDef = self:GetType(typeID)
    if ( !istable(typeDef) or !isfunction(typeDef.CanDeposit) ) then return true end

    local bAllowed, reason = typeDef.CanDeposit(client, record, rowID, definition)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or nil
    end

    return true
end

--- Asks a storage type whether one item may be taken out of a record of it, through the type's `CanWithdraw`. The server runs it on every `toBackpack` transfer; it sits beside `CanDepositItem` so both rules read the same way.
---@realm shared
---@param client Player Player taking the item.
---@param typeID string Registered storage type id of the source.
---@param record table|nil Source record (server) or cached session (client).
---@param rowID number|nil Row id being taken.
---@param definition table|nil Item definition of that row.
---@return boolean bAllowed
---@return string|nil reason Player-facing refusal when bAllowed is false.
function marauth.storage:CanWithdrawItem(client, typeID, record, rowID, definition)
    local typeDef = self:GetType(typeID)
    if ( !istable(typeDef) or !isfunction(typeDef.CanWithdraw) ) then return true end

    local bAllowed, reason = typeDef.CanWithdraw(client, record, rowID, definition)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or nil
    end

    return true
end

-- ---------------------------------------------------------------------------
-- /storageadmin
-- ---------------------------------------------------------------------------
-- Registered shared so both realms know about it; OnRun bodies run server-side at execution time (see `marauth.command:Run`).
if ( marauth.command and isfunction(marauth.command.Add) ) then
    marauth.command:Add("storageadmin", {
        displayName     = "@storage.command.admin",
        description     = "@storage.command.admin.description",
        category        = "@storage.category.admin",
        bManagementOnly = true,
        bAllowConsole   = false,
        OnRun = function(_, caller)
            if ( !marauth.util:IsValidPlayer(caller) ) then return end

            net.Start("marauth.storage.admin.toggle")
            net.Send(caller)
        end,
    })
end
