---@class marauth.lootable
--- Server-only lootable logic: instance/record bookkeeping, gating, the search + force-open interactions, the roll, refills, and the access-grant bridge into `marauth.storage`. Contents are regular storage records of type `MARAUTH_LOOTABLE_STORAGE_TYPE`, one persistent record per container instance, keyed by a position-derived binding key, so persistence, sessions, move validation, snapshot fan-out, and the container grid UI are all reused. Records are deliberately NOT registered in the storage binding registry (no `BindEntityToKey`): that would let storage's `PlayerUse` hook race the search dial and expose the record to the client-driven `storage.open` path. Instead the type is PRIVATE with no `Resolve`, so the only way in is the grant a completed search creates.
---@realm server
---@field instances table bindingKey -> { entity, typeID, bPendingCreate, pendingCallbacks } live instance registry.
---@field recordByKey table bindingKey -> recordID, hydrated from record data on `OnStorageRecordsLoaded` and extended on create.
---@field grants table steamID64 -> { recordID, entity } take-phase access grants consumed by the storage type's `CanAccess`.

-- bindingKey -> { entity, typeID, bPendingCreate, pendingCallbacks }. Rebuilt as entities (re)spawn; survives entity churn because the key derives from the spawn position.
marauth.lootable.instances = marauth.lootable.instances or {}

-- bindingKey -> recordID. The persistent half of the association; see sv_hook.lua for the hydrate pass.
marauth.lootable.recordByKey = marauth.lootable.recordByKey or {}

-- steamID64 -> { recordID, entity }. A grant exists only between a completed search and the session closing; `CanAccessRecord` re-validates it (entity alive + distance) on every storage session message.
marauth.lootable.grants = marauth.lootable.grants or {}

-- Storage type backing lootable records. PRIVATE with no Resolve means the generic binding/open paths can never hand these records out: access flows exclusively through the grant table.
local function registerStorageType()
    marauth.storage:RegisterType(MARAUTH_LOOTABLE_STORAGE_TYPE, {
        name   = "@lootable.storage.name",
        title  = "@lootable.storage.title",
        access = MARAUTH_STORAGE_ACCESS_PRIVATE,
        CanAccess = function(client, record)
            return marauth.lootable:CanAccessRecord(client, record)
        end,
        CanDeposit = function(client, record)
            return false
        end,
    })
end

-- The lootable service includes before the storage service within the same load tier (file.Find order), so the type registration defers to Initialize on a cold boot; on a hot reload storage already exists and registration happens immediately.
if ( istable(marauth.storage) and isfunction(marauth.storage.RegisterType) ) then
    registerStorageType()
else
    hook.Add("Initialize", "marauth.lootable.registerStorageType", registerStorageType)
end

-- ---------------------------------------------------------------------------
-- Instance registry
-- ---------------------------------------------------------------------------

--- Derives the stable binding key for an arbitrary world position. Split out from `DeriveKey` so callers that need the key for somewhere an entity has not moved to yet (the world builder's move path, which has to migrate the storage record before the entity shifts) do not have to restate the `"lootable|"` prefix and risk the two derivations drifting apart.
---@realm server
---@param position Vector World position to derive from.
---@return string bindingKey
function marauth.lootable:DeriveKeyForPosition(position)
    return "lootable|" .. marauth.storage:DeriveBindingKey(game.GetMap(), position)
end

--- Derives the stable binding key for a lootable entity from the current map and its spawn position. Physics are frozen on spawn, so the position (and therefore the key, the record, and its contents) survives map restarts.
---@realm server
---@param entity Entity Lootable entity.
---@return string bindingKey
function marauth.lootable:DeriveKey(entity)
    if ( isstring(entity.marauthBuilderStorageKey) ) then return entity.marauthBuilderStorageKey end

    return self:DeriveKeyForPosition(entity:GetPos())
end

-- Type fields one container may override. Everything else - the drop table, the faction gate, `CanSearch`, the container's grid - stays the type's, because an override is meant to vary the container standing in front of the player, not fork the type behind it.
local OVERRIDABLE_FIELDS = {
    name          = isstring,
    bLocked       = isbool,
    searchTime    = isnumber,
    forceOpenTime = isnumber,
    refillTime    = isnumber,
    maxItems      = isnumber,
}

--- Returns the authored per-container loot overrides, independently of its gameplay contents.
---@realm server
---@param entity Entity Lootable entity.
---@return table|nil overrides
function marauth.lootable:GetOverrides(entity)
    if ( istable(entity.lootOverrides) ) then return entity.lootOverrides end

    return nil
end

--- Layers a container's own overrides over its registered type and caches the result on the entity. The derived definition indexes the registered one, so it keeps the type's id - binding keys, storage records and the instance registry all still point at the same type - and only the fields in `OVERRIDABLE_FIELDS` differ. The cache is keyed on the definition table itself rather than its id, because a Lua refresh re-registers a type as a brand new table under the same id and a derived one still indexing the old table would serve that reload's stale drop list forever. A container that overrides nothing gets the registered definition itself, untouched.
---@realm server
---@param entity Entity Lootable entity.
---@param typeDef table|nil Registered type definition.
---@return table|nil typeDef The definition the rest of the service reads.
function marauth.lootable:ApplyOverrides(entity, typeDef)
    if ( !istable(typeDef) ) then return nil end

    local overrides = self:GetOverrides(entity)
    if ( !istable(overrides) ) then return typeDef end

    if ( entity.lootTypeDerivedFrom == typeDef and istable(entity.lootTypeDerived) ) then
        return entity.lootTypeDerived
    end

    local derived = setmetatable({}, { __index = typeDef })

    for field, isValid in pairs(OVERRIDABLE_FIELDS) do
        if ( isValid(overrides[field]) ) then
            derived[field] = overrides[field]
        end
    end

    entity.lootTypeDerived = derived
    entity.lootTypeDerivedFrom = typeDef

    return derived
end

--- Resolves the authored loot type, falling back to the registered model index, and applies the container's saved overrides.
---@realm server
---@param entity Entity Lootable entity.
---@return table|nil typeDef The resolved type definition, or nil when the entity matches no registered type.
function marauth.lootable:ResolveType(entity)
    if ( !IsValid(entity) ) then return nil end

    if ( isstring(entity.lootTypeID) ) then
        return self:ApplyOverrides(entity, self:GetType(entity.lootTypeID))
    end

    local typeID = isstring(entity.lootType) and entity.lootType or nil

    if ( typeID == nil ) then
        typeID = self:GetTypeForModel(entity:GetModel())
    end

    local typeDef = typeID != nil and self:GetType(typeID) or nil
    if ( istable(typeDef) ) then
        entity.lootTypeID = typeDef.id
    end

    return self:ApplyOverrides(entity, typeDef)
end

--- Registers a lootable entity with the service: resolves its type, derives + caches its binding key, records the instance, and stamps the NW2 state the client reads. Entities without a resolvable type stay inert props. Idempotent and safe to re-run (PostCleanupMap respawns, lazy fallback at first Use).
---@realm server
---@param entity Entity Freshly spawned lootable entity.
function marauth.lootable:SetupEntity(entity)
    if ( !IsValid(entity) ) then return end

    local typeDef = self:ResolveType(entity)
    if ( !istable(typeDef) ) then
        marauth.util:PrintDebug("[Lootable] no type for model '" .. entity:GetModel() .. "', entity stays inert")
        return
    end

    local key = self:DeriveKey(entity)
    entity.lootableKey = key

    local instance = self.instances[key]
    if ( !istable(instance) ) then
        instance = {}
        self.instances[key] = instance
    end

    instance.entity = entity
    instance.typeID = typeDef.id

    self:RefreshEntityState(entity, typeDef)
end

--- Re-stamps an entity's NW2 name / locked / next-refill state from its type definition and (when one exists) its record. Called on setup and after the record hydrate pass so nameplates are correct even for containers searched in a previous session.
---@realm server
---@param entity Entity Lootable entity.
---@param typeDef table Resolved type definition.
function marauth.lootable:RefreshEntityState(entity, typeDef)
    if ( !IsValid(entity) or !istable(typeDef) ) then return end

    local record = isstring(entity.lootableKey) and self:GetRecordForKey(entity.lootableKey) or nil

    local nextRefillAt = 0
    if ( istable(record) ) then
        local lastRollAt = tonumber(record:GetData().lastRollAt) or 0
        if ( lastRollAt > 0 ) then
            nextRefillAt = lastRollAt + typeDef.refillTime
        end
    end

    entity:SetNW2String(MARAUTH_LOOTABLE_NW_NAME, typeDef.name)
    entity:SetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, self:IsLocked(record, typeDef))
    entity:SetNW2Int(MARAUTH_LOOTABLE_NW_NEXT_REFILL, nextRefillAt)
    entity:SetNW2Int(MARAUTH_LOOTABLE_NW_LEVEL, tonumber(typeDef.scavengeLevel) or 1)
    entity:SetNW2String(MARAUTH_LOOTABLE_NW_SKILL, self:GetSkill(typeDef) or "")
end

-- ---------------------------------------------------------------------------
-- Record association
-- ---------------------------------------------------------------------------

--- Returns the storage record attached to a binding key, or nil when the container has never been searched (or records have not hydrated yet).
---@realm server
---@param bindingKey string Position-derived binding key.
---@return table|nil record
function marauth.lootable:GetRecordForKey(bindingKey)
    if ( !isstring(bindingKey) ) then return nil end

    local recordID = self.recordByKey[bindingKey]
    if ( !recordID ) then return nil end

    local record = marauth.storage:GetRecord(recordID)
    if ( !istable(record) ) then
        self.recordByKey[bindingKey] = nil
        return nil
    end

    return record
end

--- Resolves (or lazily creates) the storage record backing an entity's binding key, then invokes the callback with it (nil on failure). Racing searchers share one INSERT through the pending-callback queue. Newly created records get their backing inventory resized to the type's grid, since the storage type itself carries no dimensions.
---@realm server
---@param entity Entity Lootable entity.
---@param typeDef table Resolved type definition.
---@param callback function function(record|nil)
function marauth.lootable:EnsureRecord(entity, typeDef, callback)
    local key = entity.lootableKey
    if ( !isstring(key) ) then
        callback(nil)
        return
    end

    local record = self:GetRecordForKey(key)
    if ( istable(record) ) then
        callback(record)
        return
    end

    local instance = self.instances[key]
    if ( !istable(instance) ) then
        callback(nil)
        return
    end

    if ( instance.bPendingCreate ) then
        instance.pendingCallbacks[#instance.pendingCallbacks + 1] = callback
        return
    end

    instance.bPendingCreate = true
    instance.pendingCallbacks = { callback }

    marauth.storage:CreateRecord(MARAUTH_LOOTABLE_STORAGE_TYPE, 0, {
        bindingKey = key,
        lootType   = typeDef.id,
        lastRollAt = 0,
        bLocked    = typeDef.bLocked,
        title      = typeDef.name,
    }, function(bSuccess, created)
        instance.bPendingCreate = false
        local callbacks = instance.pendingCallbacks or {}
        instance.pendingCallbacks = nil

        if ( !bSuccess or !istable(created) ) then
            marauth.util:PrintError("[Lootable] failed to create record for " .. key)

            for i = 1, #callbacks do
                callbacks[i](nil)
            end

            return
        end

        self.recordByKey[key] = created:GetID()

        local inventory = created:GetInventory()
        if ( istable(inventory) ) then
            inventory.width  = typeDef.width
            inventory.height = typeDef.height
            marauth.inventory:Save(inventory)
        end

        for i = 1, #callbacks do
            callbacks[i](created)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Gating
-- ---------------------------------------------------------------------------

--- Returns whether the character's faction passes the type's allow-list. Entries may be numeric faction indexes or faction uniqueID strings; an empty / absent list allows everyone.
---@realm server
---@param character table Character of the searching player.
---@param list table|nil Faction allow-list from the type definition.
---@return boolean bAllowed
local function isFactionAllowed(character, list)
    if ( !istable(list) or #list == 0 ) then return true end

    local index = character:GetFaction()
    local factionTable = character:GetFactionTable()
    local uniqueID = istable(factionTable) and factionTable.id or nil

    for i = 1, #list do
        local entry = list[i]
        if ( tonumber(entry) == index ) then return true end
        if ( isstring(entry) and entry == uniqueID ) then return true end
    end

    return false
end

--- Runs every server-side gate for searching (and force-opening) a container: valid character, faction allow-list, required item, the type's `CanSearch` override, and the `CanPlayerSearchLootable` hook. Called both before the dial starts and again when it completes, because state can change during the hold.
---@realm server
---@param client Player Searching player.
---@param entity Entity Lootable entity.
---@param typeDef table Resolved type definition.
---@return boolean bAllowed
---@return string|nil reason Denial message for the player when bAllowed is false.
function marauth.lootable:CanSearch(client, entity, typeDef)
    if ( !marauth.inventory:CanInteract(client) ) then return false, "@lootable.denied.downed" end
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false, "@lootable.denied.character" end

    if ( !isFactionAllowed(character, typeDef.factions) ) then
        return false, "@lootable.denied.faction"
    end

    local requiredLevel = tonumber(typeDef.scavengeLevel) or 1
    local skillID = self:GetSkill(typeDef)
    if ( skillID and requiredLevel > 1 and self:GetSearcherLevel(client, typeDef) < requiredLevel ) then
        local skill = marauth.progression.skill:Get(skillID)
        local skillName = istable(skill) and skill.name or skillID

        return false, marauth.language:Pack("lootable.denied.level", skillName, requiredLevel)
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerSearchLootable", client, entity, typeDef)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@lootable.denied.default"
    end

    if ( isstring(typeDef.requiredItem) and !client:HasItem(typeDef.requiredItem) ) then
        local itemDef = marauth.item:Get(typeDef.requiredItem)
        local itemName = istable(itemDef) and itemDef.name or typeDef.requiredItem
        return false, marauth.language:Pack("lootable.denied.item", itemName)
    end

    if ( isfunction(typeDef.CanSearch) ) then
        local bAllowed, reason = typeDef.CanSearch(client, entity)
        if ( bAllowed == false ) then
            return false, isstring(reason) and reason or "@lootable.denied.default"
        end
    end

    return true
end

--- Returns the container's current locked state: the record's persisted flag when a record exists, otherwise the type default.
---@realm server
---@param record table|nil Storage record, when the container has one.
---@param typeDef table Resolved type definition.
---@return boolean bLocked
function marauth.lootable:IsLocked(record, typeDef)
    if ( istable(record) ) then
        return record:GetData().bLocked == true
    end

    return typeDef.bLocked
end

--- Returns whether a locked type's container should re-arm its lock. The lock re-arms once per contents cycle: only when a roll happened after the last force-open AND the refill window has since elapsed. Without the force-open comparison a freshly forced container would re-lock on the very next Use (its roll timestamp is still stale) and never become searchable.
---@realm server
---@param record table Storage record backing the container.
---@param typeDef table Resolved type definition.
---@return boolean bShouldRelock
function marauth.lootable:ShouldRelock(record, typeDef)
    if ( !typeDef.bLocked ) then return false end

    local data = record:GetData()
    if ( data.bLocked == true ) then return false end
    if ( !self:NeedsRefill(record, typeDef) ) then return false end

    return ( tonumber(data.lastForcedAt) or 0 ) <= ( tonumber(data.lastRollAt) or 0 )
end

-- ---------------------------------------------------------------------------
-- Use entrypoint + interactions
-- ---------------------------------------------------------------------------

--- Single entry point delegated to by `marauth_base_lootable:Use`. Validates gating, serializes searchers, lazily re-arms locks whose refill window elapsed, and routes into the search or force-open interaction.
---@realm server
---@param client Player Using player.
---@param entity Entity Lootable entity.
function marauth.lootable:BeginUse(client, entity)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(entity) ) then return end

    if ( !isstring(entity.lootableKey) ) then
        self:SetupEntity(entity)
    end

    local typeDef = self:ResolveType(entity)
    if ( !istable(typeDef) ) then return end

    if ( entity.bBeingSearched ) then
        client:Notify("@lootable.busy", MARAUTH_TYPE_NOTICE)
        return
    end

    local record = self:GetRecordForKey(entity.lootableKey)

    if ( istable(record) and self:ShouldRelock(record, typeDef) ) then
        record.data.bLocked = true
        marauth.storage:SaveRecord(record)
        entity:SetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, true)
    end

    local bAllowed, reason = self:CanSearch(client, entity, typeDef)
    if ( !bAllowed ) then
        client:Notify(reason or "@lootable.denied.default", MARAUTH_TYPE_ALERT)
        return
    end

    if ( self:IsLocked(record, typeDef) ) then
        self:BeginForceOpen(client, entity, typeDef)
        return
    end

    self:BeginSearch(client, entity, typeDef)
end

--- Marks the entity as claimed by an interaction and starts the timed dial. Shared by the search and force-open flows so both serialize through `bBeingSearched`.
---@realm server
---@param client Player Interacting player.
---@param entity Entity Lootable entity.
---@param duration number Dial duration in seconds.
---@param label string Dial label.
---@param onComplete function function(client, entity) invoked after the flag is cleared.
local function beginDial(client, entity, duration, label, onComplete)
    entity.bBeingSearched = true
    entity.searcher = client

    marauth.interaction:Begin(client, {
        duration = duration,
        label    = label,
        color    = MARAUTH_COLOR_GRAY,
        ctx      = { container = entity },
        onComplete = function(completer, ctx)
            if ( IsValid(ctx.container) ) then
                ctx.container.bBeingSearched = false
                ctx.container.searcher = nil
            end

            onComplete(completer, ctx.container)
        end,
        onCancel = function(_, _, ctx)
            if ( IsValid(ctx.container) ) then
                ctx.container.bBeingSearched = false
                ctx.container.searcher = nil
            end
        end,
        onCheck = function(checker, ctx)
            return marauth.inventory:CanInteract(checker) and IsValid(ctx.container) and checker:GetPos():DistToSqr(ctx.container:GetPos()) < ( MARAUTH_LOOTABLE_USE_DISTANCE * MARAUTH_LOOTABLE_USE_DISTANCE )
        end,
    })
end

--- Starts the search dial for an unlocked container, halving its duration for characters who previously completed a search of this entity.
---@realm server
---@param client Player Searching player.
---@param entity Entity Lootable entity.
---@param typeDef table Resolved type definition.
function marauth.lootable:BeginSearch(client, entity, typeDef)
    local character = client:GetCharacter()
    local characterID = character and character:GetID()
    local duration = typeDef.searchTime

    if ( characterID and entity.searchedCharacters and entity.searchedCharacters[characterID] ) then
        duration = duration * 0.5
    end

    if ( isstring(typeDef.searchSound) ) then
        entity:EmitSound(typeDef.searchSound)
    end

    beginDial(client, entity, duration, "@lootable.dial.search", function(completer, container)
        marauth.lootable:CompleteSearch(completer, container)
    end)
end

--- Starts the force-open dial for a locked container.
---@realm server
---@param client Player Forcing player.
---@param entity Entity Lootable entity.
---@param typeDef table Resolved type definition.
function marauth.lootable:BeginForceOpen(client, entity, typeDef)
    beginDial(client, entity, typeDef.forceOpenTime, "@lootable.dial.forceopen", function(completer, container)
        marauth.lootable:CompleteForceOpen(completer, container)
    end)
end

--- Finishes a search: re-validates gating (state can change during the dial), resolves the record and inventory, refills when the window elapsed, grants take-phase access, opens the storage session, and pushes `lootable.open` so the client surfaces the container view in the inventory tab (lootable entities carry no storage binding key, so the tab's trace flow cannot do it on its own).
---@realm server
---@param client Player Searching player.
---@param entity Entity Lootable entity.
function marauth.lootable:CompleteSearch(client, entity)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(entity) ) then return end

    local typeDef = self:ResolveType(entity)
    if ( !istable(typeDef) ) then return end

    local bAllowed, reason = self:CanSearch(client, entity, typeDef)
    if ( !bAllowed ) then
        client:Notify(reason or "@lootable.denied.default", MARAUTH_TYPE_ALERT)
        return
    end

    self:EnsureRecord(entity, typeDef, function(record)
        if ( !istable(record) ) then
            if ( IsValid(client) ) then
                client:Notify("@lootable.error.search", MARAUTH_TYPE_ALERT)
            end

            return
        end

        marauth.storage:LoadInventoryForRecord(record, function(bLoaded, inventory)
            if ( !bLoaded or !istable(inventory) ) then
                if ( marauth.util:IsValidPlayer(client) ) then
                    client:Notify("@lootable.error.search", MARAUTH_TYPE_ALERT)
                end

                return
            end

            if ( !IsValid(client) or !IsValid(entity) ) then return end
            if ( client:GetPos():DistToSqr(entity:GetPos()) > ( MARAUTH_LOOTABLE_USE_DISTANCE * MARAUTH_LOOTABLE_USE_DISTANCE ) ) then return end

            typeDef = marauth.lootable:ResolveType(entity)
            if ( !istable(typeDef) ) then return end

            local bStillAllowed, currentReason = marauth.lootable:CanSearch(client, entity, typeDef)
            if ( !bStillAllowed ) then
                client:Notify(currentReason or "@lootable.denied.default", MARAUTH_TYPE_ALERT)
                return
            end

            if ( inventory.width != typeDef.width or inventory.height != typeDef.height ) then
                inventory.width  = typeDef.width
                inventory.height = typeDef.height
                marauth.inventory:Save(inventory)
            end

            local bFresh = marauth.lootable:NeedsRefill(record, typeDef)
            if ( bFresh ) then
                marauth.lootable:Refill(entity, record, typeDef, inventory, client)
            end

            marauth.lootable:GrantAccess(client, record, entity)

            local bOpened = marauth.storage:Open(client, record)
            if ( !bOpened ) then
                marauth.lootable:RevokeAccess(client)
                return
            end

            local character = client:GetCharacter()
            if ( character ) then
                entity.searchedCharacters = entity.searchedCharacters or {}
                entity.searchedCharacters[character:GetID()] = true
            end

            if ( isstring(typeDef.openSound) ) then
                entity:EmitSound(typeDef.openSound)
            end

            net.Start("marauth.lootable.open")
                net.WriteUInt(record:GetID(), 32)
                net.WriteUInt(entity:EntIndex(), 32)
            net.Send(client)

            hook.Run("OnLootableSearched", client, entity, record, bFresh)
        end)
    end)
end

--- Finishes a force-open: re-validates gating, ensures the record exists (so the unlocked state persists across restarts), clears the lock, stamps `lastForcedAt` (the once-per-cycle anchor `ShouldRelock` compares against), and mirrors the state to the client.
---@realm server
---@param client Player Forcing player.
---@param entity Entity Lootable entity.
function marauth.lootable:CompleteForceOpen(client, entity)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(entity) ) then return end

    local typeDef = self:ResolveType(entity)
    if ( !istable(typeDef) ) then return end

    local bAllowed, reason = self:CanSearch(client, entity, typeDef)
    if ( !bAllowed ) then
        client:Notify(reason or "@lootable.denied.default", MARAUTH_TYPE_ALERT)
        return
    end

    self:EnsureRecord(entity, typeDef, function(record)
        if ( !istable(record) ) then
            if ( IsValid(client) ) then
                client:Notify("@lootable.error.forceopen", MARAUTH_TYPE_ALERT)
            end

            return
        end

        if ( !IsValid(client) or !IsValid(entity) ) then return end

        typeDef = marauth.lootable:ResolveType(entity)
        if ( !istable(typeDef) ) then return end

        local bStillAllowed, currentReason = marauth.lootable:CanSearch(client, entity, typeDef)
        if ( !bStillAllowed ) then
            client:Notify(currentReason or "@lootable.denied.default", MARAUTH_TYPE_ALERT)
            return
        end

        record.data.bLocked = false
        record.data.lastForcedAt = os.time()
        marauth.storage:SaveRecord(record)
        entity:SetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false)

        if ( isstring(typeDef.lockBreakSound) ) then
            entity:EmitSound(typeDef.lockBreakSound)
        end

        hook.Run("OnLootableForcedOpen", client, entity, record)
    end)
end

-- ---------------------------------------------------------------------------
-- Refill + roll
-- ---------------------------------------------------------------------------

--- Returns whether the record's refill window has elapsed (or it has never rolled). A `refillTime` of 0 therefore re-rolls on every search.
---@realm server
---@param record table Storage record backing the container.
---@param typeDef table Resolved type definition.
---@return boolean bNeedsRefill
function marauth.lootable:NeedsRefill(record, typeDef)
    local lastRollAt = tonumber(record:GetData().lastRollAt) or 0
    return lastRollAt == 0 or ( os.time() - lastRollAt ) >= typeDef.refillTime
end

--- Wipes and re-rolls a container's contents. Every session watching the record is closed first so nobody drags items out of a mid-wipe grid, the roll timestamp is persisted (so restarts don't insta-refill), and the entity's refill NW2 is re-stamped. The roll uses the searcher's skill level, so whoever triggers a refill decides how good it is for everyone who opens it before the next one; a refill without a searcher (the admin reroll) rolls at level 1.
---@realm server
---@param entity Entity Lootable entity (used for the NW2 stamp and the hook payload).
---@param record table Storage record backing the container.
---@param typeDef table Resolved type definition.
---@param inventory table Loaded inventory backing the record.
---@param client Player|nil Searcher whose skill level shapes the roll.
function marauth.lootable:Refill(entity, record, typeDef, inventory, client)
    local watchers = {}
    for steamID, session in pairs(marauth.storage.sessions) do
        if ( session.recordID == record:GetID() ) then
            watchers[#watchers + 1] = steamID
        end
    end

    for i = 1, #watchers do
        local watcher = player.GetBySteamID64(watchers[i])
        if ( marauth.util:IsValidPlayer(watcher) ) then
            marauth.storage:Close(watcher)
        end

        self:RevokeAccess(watchers[i])
    end

    inventory:Wipe(nil)

    local level = marauth.util:IsValidPlayer(client) and self:GetSearcherLevel(client, typeDef) or 1
    local added = self:Roll(typeDef, inventory, level)

    record.data.lastRollAt = os.time()
    marauth.storage:SaveRecord(record)

    if ( IsValid(entity) ) then
        entity:SetNW2Int(MARAUTH_LOOTABLE_NW_NEXT_REFILL, os.time() + typeDef.refillTime)
    end

    hook.Run("OnLootableRolled", entity, record, typeDef, added, client, level)
end

--- Returns a drop entry's chance for a searcher of the given level: 0 below the entry's `minLevel`, otherwise `chance` climbing linearly to `maxChance` (when set) at the skill ceiling. Clamped to 0-100.
---@realm server
---@param entry table Drop entry.
---@param level number Searcher's skill level.
---@return number chance
function marauth.lootable:GetDropChance(entry, level)
    local chance = math.Clamp(tonumber(entry.chance) or 100, 0, 100)
    local minLevel = tonumber(entry.minLevel) or 1
    if ( level < minLevel ) then return 0 end

    local maxChance = tonumber(entry.maxChance)
    if ( !maxChance ) then return chance end

    local ceiling = MARAUTH_CONFIG_SKILL_MAX_LEVEL or 99
    if ( ceiling <= minLevel ) then return math.Clamp(maxChance, 0, 100) end

    local fraction = math.Clamp(( level - minLevel ) / ( ceiling - minLevel ), 0, 1)

    return math.Clamp(Lerp(fraction, chance, maxChance), 0, 100)
end

--- Returns how many item rows a roll may place for a searcher of the given level: the type's `maxItems`, plus one per `bonusItemsPerLevels` levels above its `scavengeLevel`.
---@realm server
---@param typeDef table Resolved type definition.
---@param level number Searcher's skill level.
---@return number maxItems
function marauth.lootable:GetMaxItems(typeDef, level)
    local step = tonumber(typeDef.bonusItemsPerLevels)
    if ( !step or step <= 0 ) then return typeDef.maxItems end

    local above = math.max(0, level - ( tonumber(typeDef.scavengeLevel) or 1 ))

    return typeDef.maxItems + math.floor(above / step)
end

--- Rolls independent percentage drops into a capped inventory, optionally shuffling probabilistic entries after guaranteed drops. Each entry's chance and the row cap follow the searcher's skill level (see `GetDropChance` and `GetMaxItems`).
---@realm server
---@param typeDef table Resolved type definition.
---@param inventory table Inventory to roll into.
---@param level number|nil Searcher's skill level, 1 when omitted.
---@return number added Count of item rows placed.
function marauth.lootable:Roll(typeDef, inventory, level)
    level = tonumber(level) or 1

    local maxItems = self:GetMaxItems(typeDef, level)
    local added = 0
    local order = {}
    local guaranteed = {}
    for i = 1, #typeDef.drops do
        local entry = typeDef.drops[i]
        if ( typeDef.bShuffleDrops and istable(entry) and (tonumber(entry.chance) or 100) >= 100 ) then
            guaranteed[#guaranteed + 1] = i
        else
            order[#order + 1] = i
        end
    end

    if ( typeDef.bShuffleDrops ) then
        for i = #order, 2, -1 do
            local j = math.random(i)
            order[i], order[j] = order[j], order[i]
        end

        for i = #guaranteed, 1, -1 do
            table.insert(order, 1, guaranteed[i])
        end
    end

    for i = 1, #order do
        if ( added >= maxItems ) then break end

        local entry = typeDef.drops[order[i]]
        if ( !istable(entry) or !isstring(entry.item) ) then continue end

        local chance = self:GetDropChance(entry, level)
        if ( chance <= 0 ) then continue end
        if ( math.Rand(0, 100) > chance ) then continue end

        local amount = 1
        if ( istable(entry.amount) ) then
            local minAmount = tonumber(entry.amount.min or entry.amount[1]) or 1
            local maxAmount = tonumber(entry.amount.max or entry.amount[2]) or minAmount
            amount = math.random(minAmount, math.max(minAmount, maxAmount))
        else
            amount = math.max(1, tonumber(entry.amount) or 1)
        end

        amount = math.min(amount, maxItems - added)

        local _, rowIDs, code = inventory:AddItem(entry.item, amount)
        added = added + #rowIDs

        if ( code == "UNKNOWN_CLASS" ) then
            marauth.util:PrintWarning("[Lootable] type '" .. typeDef.id .. "' drop '" .. entry.item .. "' is not a registered item, skipping")
        elseif ( code == "NO_SPACE" ) then
            break
        end
    end

    if ( added == 0 and typeDef.bNeverEmpty ) then
        added = self:RollFallback(typeDef, inventory, level)
    end

    return added
end

--- Places one weighted-random drop when a roll came up empty on a type flagged `bNeverEmpty`, so a container that is meant to hold supplies is not left bare for a whole refill window by bad luck. Entries the searcher's level cannot reach are never picked.
---@realm server
---@param typeDef table Resolved type definition.
---@param inventory table Inventory to roll into.
---@param level number|nil Searcher's skill level, 1 when omitted.
---@return number added Count of item rows placed.
function marauth.lootable:RollFallback(typeDef, inventory, level)
    level = tonumber(level) or 1

    local candidates = {}
    local total = 0
    for i = 1, #typeDef.drops do
        local entry = typeDef.drops[i]
        local chance = istable(entry) and isstring(entry.item) and self:GetDropChance(entry, level) or 0
        if ( chance > 0 and marauth.item:Get(entry.item) ) then
            candidates[#candidates + 1] = { entry = entry, chance = chance }
            total = total + chance
        end
    end

    if ( total <= 0 ) then return 0 end

    local pick = math.Rand(0, total)
    for i = 1, #candidates do
        pick = pick - candidates[i].chance
        if ( pick <= 0 or i == #candidates ) then
            local _, rowIDs = inventory:AddItem(candidates[i].entry.item, 1)
            return #rowIDs
        end
    end

    return 0
end

-- ---------------------------------------------------------------------------
-- Access grants (the bridge into marauth.storage's session validation)
-- ---------------------------------------------------------------------------

--- Grants a player take-phase access to a record. Consumed by the storage type's `CanAccess`, which `marauth.storage:GetSession` re-runs on every session message.
---@realm server
---@param client Player Player who completed the search.
---@param record table Storage record backing the container.
---@param entity Entity Container entity the distance check anchors to.
function marauth.lootable:GrantAccess(client, record, entity)
    self.grants[client:SteamID64()] = {
        recordID = record:GetID(),
        entity   = entity,
    }
end

--- Revokes a player's take-phase grant. Accepts a Player or a SteamID64 string (disconnect cleanup).
---@realm server
---@param client Player|string Player or SteamID64 whose grant to clear.
function marauth.lootable:RevokeAccess(client)
    local key = isstring(client) and client or ( marauth.util:IsValidPlayer(client) and client:SteamID64() or nil )
    if ( !key ) then return end

    self.grants[key] = nil
end

--- Storage `CanAccess` for lootable records: requires a live grant matching the record, a valid container entity, current search permission, and the player still within take distance. Failing any of these makes the open session self-destruct on its next message.
---@realm server
---@param client Player Player attempting a session operation.
---@param record table Storage record being accessed.
---@return boolean bAllowed
function marauth.lootable:CanAccessRecord(client, record)
    if ( !marauth.util:IsValidPlayer(client) or !istable(record) ) then return false end

    local grant = self.grants[client:SteamID64()]
    if ( !istable(grant) or grant.recordID != record:GetID() ) then return false end
    if ( !IsValid(grant.entity) ) then return false end

    local typeDef = self:ResolveType(grant.entity)
    if ( !istable(typeDef) or !self:CanSearch(client, grant.entity, typeDef) ) then
        self:RevokeAccess(client)
        return false
    end

    return client:EyePos():DistToSqr(grant.entity:GetPos()) <= ( MARAUTH_LOOTABLE_ACCESS_DISTANCE * MARAUTH_LOOTABLE_ACCESS_DISTANCE )
end

-- ---------------------------------------------------------------------------
-- Admin
-- ---------------------------------------------------------------------------

--- Force-refills a container regardless of its refill window (backing surface of `/lootablerefresh`). Returns false with a code when the entity has no type (`NO_TYPE`) or has never been searched (`NEVER_SEARCHED`: nothing to reroll, the first search rolls fresh anyway).
---@realm server
---@param entity Entity Container entity to reroll.
---@return boolean bSuccess True when the refill was dispatched.
---@return string|nil code Failure code when bSuccess is false.
function marauth.lootable:ForceRefresh(entity)
    if ( !IsValid(entity) ) then return false, "NO_TYPE" end

    if ( !isstring(entity.lootableKey) ) then
        self:SetupEntity(entity)
    end

    local typeDef = self:ResolveType(entity)
    if ( !istable(typeDef) ) then return false, "NO_TYPE" end

    local record = self:GetRecordForKey(entity.lootableKey)
    if ( !istable(record) ) then return false, "NEVER_SEARCHED" end

    marauth.storage:LoadInventoryForRecord(record, function(bLoaded, inventory)
        if ( !bLoaded or !istable(inventory) ) then return end

        marauth.lootable:Refill(entity, record, typeDef, inventory)
    end)

    return true
end

--- Expires every searched container at once (backing surface of `/lootableregenerate`): the roll timestamp is cleared so the next search of each one rolls fresh at that searcher's skill level, locked types re-arm their lock, and anyone with a container open is closed out of it. Nothing is rolled here, so the cost is one record save per container however many items they hold. Containers that were never searched have no record and already roll fresh.
---@realm server
---@return number count Count of containers expired.
function marauth.lootable:RegenerateAll()
    local expired = {}
    marauth.storage:ForEachRecord(function(record)
        expired[record:GetID()] = record
    end, function(record)
        return record:GetType() == MARAUTH_LOOTABLE_STORAGE_TYPE
    end)

    local watchers = {}
    for steamID, session in pairs(marauth.storage.sessions) do
        if ( expired[session.recordID] ) then
            watchers[#watchers + 1] = steamID
        end
    end

    for i = 1, #watchers do
        local watcher = player.GetBySteamID64(watchers[i])
        if ( marauth.util:IsValidPlayer(watcher) ) then
            marauth.storage:Close(watcher)
        end

        self:RevokeAccess(watchers[i])
    end

    local count = 0
    for _, record in pairs(expired) do
        record.data = istable(record.data) and record.data or {}

        local data = record.data
        local instance = isstring(data.bindingKey) and self.instances[data.bindingKey] or nil
        local entity = istable(instance) and instance.entity or nil
        local typeDef = IsValid(entity) and self:ResolveType(entity) or self:GetType(data.lootType)

        data.lastRollAt = 0
        data.lastForcedAt = nil

        if ( istable(typeDef) ) then
            data.bLocked = typeDef.bLocked
        end

        marauth.storage:SaveRecord(record)

        if ( IsValid(entity) and istable(typeDef) ) then
            self:RefreshEntityState(entity, typeDef)
        end

        count = count + 1
    end

    hook.Run("OnLootablesRegenerated", count)

    return count
end
