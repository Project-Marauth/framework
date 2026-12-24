local ADDON = ADDON
local BUILDER = marauth.builder

local RETIRED_TOOL_MODES = {
    "builder_entity",
    "builder_lootable",
    "builder_manage",
    "builder_npc",
    "builder_prop",
    "builder_zone",
    "zone",
    "npc_chain",
    "npc_inspect",
    "npc_place",
}

--- Removes deleted authoring tools from registries and already-created toolguns.
function BUILDER:RetireLegacyTools()
    local stored = marauth.tool and marauth.tool.stored or {}
    local definition = weapons.GetStored("gmod_tool")

    for _, mode in ipairs(RETIRED_TOOL_MODES) do
        stored[mode] = nil

        if ( definition and definition.Tool ) then
            definition.Tool[mode] = nil
        end
    end

    for _, entity in ents.Iterator() do
        if ( entity:GetClass() == "gmod_tool" and istable(entity.Tool) ) then
            for _, mode in ipairs(RETIRED_TOOL_MODES) do
                local tool = entity.Tool[mode]
                if ( tool and tool.ReleaseGhostEntity ) then
                    tool:ReleaseGhostEntity()
                end

                entity.Tool[mode] = nil
            end
        end
    end
end

--- Loads the saved baseline after schema registries and map entities exist.
function ADDON:InitPostEntity()
    BUILDER.prefabs = BUILDER:DecodeValue(marauth.util:ReadJSON(marauth.util:BuildDataPath("build_prefabs"), true) or {})
    BUILDER:Load()
end

--- Retires obsolete runtime registrations after a successful layout migration.
function BUILDER:RetireLegacyRuntime()
    if ( self.readOnly ) then
        return
    end

    self:RetireLegacyTools()

    local commands = marauth.command and marauth.command.registry or {}
    commands.builderexport = nil
    commands.builderclear = nil

    for event, registrations in pairs(hook.GetTable()) do
        for id in pairs(registrations) do
            if ( isstring(id) and (string.StartWith(id, "marauth_addon_hook_scenery_") or id == "marauth_addon_hook_npcs_InitPostEntity" or id == "marauth_addon_hook_builder_OnPhysgunFreeze" or id == "marauth_addon_hook_builder_ShutDown") ) then
                hook.Remove(event, id)
            end
        end
    end

    if ( marauth.scenery ) then
        for _, entity in pairs(marauth.scenery.active or {}) do
            if ( IsValid(entity) and !entity:CreatedByMap() ) then
                entity:Remove()
            end
        end

        marauth.scenery = nil
    end

    if ( marauth.addon and marauth.addon.stored.scenery ) then
        marauth.addon.stored.scenery = nil
    end

    for _, entity in ipairs(ents.FindByClass("marauth_zone_trigger")) do
        if ( !entity:CreatedByMap() ) then
            entity:Remove()
        end
    end
end

--- Repairs builder services on Lua refresh without replacing the live world's temporary state.
function ADDON:OnReloaded()
    BUILDER:ReloadLiveLayout()
end

--- Flushes pending authored edits on shutdown without capturing or rewriting the live world.
function ADDON:ShutDown()
    if ( BUILDER.layout and !BUILDER.readOnly and !BUILDER:FlushJournal() ) then
        marauth.util:PrintWarning("[Build Mode] Shutdown autosave failed; the last verified save has been preserved.")
    end
end

--- Suppresses action captures during engine cleanup.
function ADDON:PreCleanupMap()
    BUILDER.bRestoring = true
end

--- Restores authored data after cleanup without saving transient world changes.
function ADDON:PostCleanupMap()
    BUILDER:Restore()
end

--- Gives placed physics props their authored health whenever the layout spawns them.
---@param entity Entity
---@param record table
function ADDON:MarauthBuilderRestoreEntity(entity, record)
    BUILDER:ApplyPropHealth(entity, record)
end

--- Keeps unbreakable placed props whole and runs authored prop health.
---@param entity Entity
---@param dmginfo CTakeDamageInfo
---@return boolean|nil bBlock
function ADDON:EntityTakeDamage(entity, dmginfo)
    return BUILDER:HandlePropDamage(entity, dmginfo)
end

--- Starts the respawn timer of a placed prop that has just been broken.
---@param attacker Entity
---@param entity Entity
function ADDON:PropBreak(attacker, entity)
    BUILDER:QueuePropRespawn(entity)
end

--- Drops ephemeral mode and protection on disconnect.
---@param client Player
function ADDON:PlayerDisconnected(client)
    local state = BUILDER:GetState(client)
    local bProtected = state.enabled == true and state.safety == true
    BUILDER.syncTransfers[client] = nil
    BUILDER.syncedClients[client] = nil
    BUILDER.mirrorClients[client] = nil
    BUILDER.historySent[client] = nil
    BUILDER.states[client:SteamID64()] = nil
    BUILDER.redo[client:SteamID64()] = nil

    if ( bProtected ) then
        BUILDER:SyncProtection(client:SteamID64())
    end
end

--- Revalidates active sessions after permission changes without sampling world state.
function ADDON:Think()
    BUILDER:CheckPersistence()

    if ( CurTime() < (BUILDER.nextPrivilegeCheck or 0) ) then
        return
    end

    BUILDER.nextPrivilegeCheck = CurTime() + 1
    BUILDER:CheckDailySnapshot()

    for _, client in player.Iterator() do
        local state = BUILDER:GetState(client)

        if ( state.enabled and !BUILDER:CanUse(client) ) then
            state.enabled = false
            state.safety = false
            BUILDER:SyncState(client)
            BUILDER:SyncProtection(client:SteamID64())
        end
    end
end

--- Captures an already authorized stock action and always releases its temporary authority.
---@param client Player
---@param operation? table
---@param callback function
---@return boolean
---@return string|nil
function BUILDER:RunNativeCapture(client, operation, callback)
    local previousClient = self.nativeCaptureClient
    local previousOperation = self.nativeOperation
    local previousLive = self.liveCaptured
    local previousConstraints = self.capturedConstraints
    self.nativeCaptureClient = client
    self.nativeOperation = operation
    local bCalled, bSuccess, reason = pcall(callback)
    self.nativeCaptureClient = previousClient
    self.nativeOperation = previousOperation
    self.liveCaptured = previousLive
    self.capturedConstraints = previousConstraints

    if ( !bCalled ) then
        marauth.util:PrintError("Build Mode native capture failed: " .. tostring(bSuccess))
        return false, "@builder.server.action_not_saved"
    end

    return bSuccess, reason
end

--- Adopts a Sandbox spawn without replacing its existing native undo entry.
---@param client Player
---@param entity Entity
---@return boolean
---@return string|nil
function BUILDER:AdoptNativeSpawn(client, entity)
    local bPrevious = self.bSkipNativeUndo
    self.bSkipNativeUndo = true
    local bCalled, bSuccess, reason = pcall(self.Adopt, self, client, entity)
    self.bSkipNativeUndo = bPrevious

    if ( !bCalled ) then
        marauth.util:PrintError("Build Mode spawn capture failed: " .. tostring(bSuccess))
        return false, "@builder.server.object_not_saved"
    end

    return bSuccess, reason
end

--- Defers capture until Sandbox factories finish configuring their spawned entity.
---@param client Player
---@param entity Entity
function BUILDER:QueueSpawn(client, entity)
    if ( self.bRestoring or !self:IsBuilding(client) or !IsValid(entity) ) then
        return
    end

    timer.Simple(0, function()
        if ( !IsValid(client) or !IsValid(entity) or !self:IsBuilding(client) or entity.marauthBuilderID ) then
            return
        end

        local bSuccess, reason = self:AdoptNativeSpawn(client, entity)
        if ( !bSuccess ) then
            self:Respond(client, false, reason)
        end
    end)
end

function ADDON:PlayerSpawnedProp(client, model, entity)
    BUILDER:QueueSpawn(client, entity)
end

function ADDON:PlayerSpawnedRagdoll(client, model, entity)
    BUILDER:QueueSpawn(client, entity)
end

function ADDON:PlayerSpawnedEffect(client, model, entity)
    BUILDER:QueueSpawn(client, entity)
end

function ADDON:PlayerSpawnedSENT(client, entity)
    BUILDER:QueueSpawn(client, entity)
end

function ADDON:PlayerSpawnedSWEP(client, entity)
    BUILDER:QueueSpawn(client, entity)
end

--- Treats pickup as a temporary manipulation while honoring the placement owner's safety.
---@param client Player
---@param entity Weapon
function ADDON:PlayerCanPickupWeapon(client, entity)
    if ( !IsValid(entity) or !entity.marauthBuilderID ) then
        return
    end

    local bAllowed, reason = BUILDER:CanManipulate(client, entity)
    if ( !bAllowed ) then
        BUILDER:Respond(client, false, reason)
        return false
    end
end

--- Stops the use key lifting a saved prop outside Build Mode.
---@param client Player
---@param entity Entity
---@return boolean|nil
function ADDON:AllowPlayerPickup(client, entity)
    if ( !BUILDER:CanCarry(client, entity) ) then
        return false
    end
end

--- Stops the hands weapon lifting a saved prop outside Build Mode.
---@param client Player
---@param entity Entity
---@return boolean|nil
function ADDON:PlayerCanPickup(client, entity)
    if ( !BUILDER:CanCarry(client, entity) ) then
        return false
    end
end

function ADDON:PlayerSpawnedNPC(client, entity)
    BUILDER:QueueSpawn(client, entity)
end

function ADDON:PlayerSpawnedVehicle(client, entity)
    BUILDER:QueueSpawn(client, entity)
end

--- Captures group movement when the physics gun releases its hold.
---@param client Player
---@param entity Entity
function ADDON:PhysgunDrop(client, entity)
    if ( !IsValid(entity) ) then
        return
    end

    local connected = BUILDER:CollectActionEntities(entity)

    timer.Simple(0, function()
        if ( !IsValid(client) ) then
            return
        end

        local bSuccess, reason = BUILDER:RunNativeCapture(client, nil, function()
            return BUILDER:CaptureEdit(client, connected, "Move objects")
        end)

        if ( reason and !bSuccess ) then
            BUILDER:Respond(client, false, reason)
        end
    end)
end

--- Stores intentional freeze and unfreeze operations.
---@param client Player
---@param entity Entity
function ADDON:PlayerFrozeObject(client, entity)
    if ( IsValid(entity) ) then
        BUILDER:RunNativeCapture(client, nil, function()
            return BUILDER:CaptureEdit(client, { entity }, "Freeze object", true)
        end)
    end
end

function ADDON:PlayerUnfrozeObject(client, entity)
    if ( IsValid(entity) ) then
        BUILDER:RunNativeCapture(client, nil, function()
            return BUILDER:CaptureEdit(client, { entity }, "Unfreeze object", true)
        end)
    end
end

--- Collects a physical system under unique entity indices, including constraint helpers.
---@param entity Entity
---@param entities? table
---@return table
function BUILDER:CollectActionEntities(entity, entities)
    entities = entities or {}
    local queue = { entity }
    local seen = {}
    local index = 1

    while ( index <= #queue ) do
        local target = queue[index]
        index = index + 1

        if ( IsValid(target) and !target:IsWorld() and !seen[target] ) then
            seen[target] = true
            entities[target:EntIndex()] = target

            for _, connected in pairs(constraint.GetAllConstrainedEntities(target) or {}) do
                if ( !seen[connected] ) then
                    queue[#queue + 1] = connected
                end
            end

            for endpoint = 1, 6 do
                local connected = target["Ent" .. endpoint]
                if ( IsValid(connected) and !seen[connected] ) then
                    queue[#queue + 1] = connected
                end
            end

            local parent = target.GetParent and target:GetParent()
            if ( IsValid(parent) and !seen[parent] ) then
                queue[#queue + 1] = parent
            end

            for _, child in ipairs(target.GetChildren and target:GetChildren() or {}) do
                if ( !seen[child] ) then
                    queue[#queue + 1] = child
                end
            end
        end
    end

    return entities
end

--- Includes entities passed to native undo callbacks as well as removal targets.
---@param undoData table
---@return table
function BUILDER:GetUndoEntities(undoData)
    local entities = {}

    for _, entity in pairs(undoData.Entities or {}) do
        if ( IsValid(entity) ) then
            entities[entity:EntIndex()] = entity
        end
    end

    local queue = {}
    for _, callback in pairs(undoData.Functions or {}) do
        queue[#queue + 1] = callback[2]
    end

    local seen = {}
    local index = 1

    while ( index <= #queue ) do
        local value = queue[index]
        index = index + 1

        if ( isentity(value) ) then
            if ( IsValid(value) ) then
                entities[value:EntIndex()] = value
            end
        elseif ( istable(value) and !seen[value] ) then
            seen[value] = true

            for _, child in pairs(value) do
                queue[#queue + 1] = child
            end
        end
    end

    return entities
end

--- Rejects blocked undos before Garry's Mod consumes their stack entry. A Build Mode entry that a later edit made stale passes, so its callback can drop it and the undo falls through to the next entry instead of sticking on top.
---@param client Player
---@param undoData table
---@return boolean
---@return string|nil
function BUILDER:ValidateUndo(client, undoData)
    local entry = undoData.marauthBuildEntry
    if ( entry and self.layout and !self.readOnly and self:IsBuilding(client) and self:IsReplayStale(entry, false) ) then
        return true
    end

    if ( entry ) then
        local bAllowed, reason = self:CanReplay(client, entry, false)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    for _, entity in pairs(self:GetUndoEntities(undoData)) do
        local bAllowed, reason = self:CanManipulate(client, entity)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    return true
end

--- Preserves both the rejected native entry and unrelated earlier undo entries.
---@param client Player
---@param undoData table
---@return boolean|nil
function ADDON:CanUndo(client, undoData)
    local bAllowed, reason = BUILDER:ValidateUndo(client, undoData)
    if ( !bAllowed ) then
        BUILDER:Respond(client, false, reason)
        return false
    end
end

--- Validates direct native undo calls and captures endpoints before they disappear.
---@param undoData table
---@return boolean|nil
function ADDON:PreUndo(undoData)
    local client = undoData.Owner
    local bAllowed, reason = BUILDER:ValidateUndo(client, undoData)
    if ( !bAllowed ) then
        BUILDER:Respond(client, false, reason)
        return false
    end

    undoData.buildRemoved = {}
    undoData.buildTouched = {}
    local seen = {}

    for _, entity in pairs(BUILDER:GetUndoEntities(undoData)) do
        BUILDER:CollectActionEntities(entity, undoData.buildTouched)
    end

    for _, entity in pairs(undoData.Entities or {}) do
        if ( IsValid(entity) and entity.marauthBuilderID and !seen[entity.marauthBuilderID] ) then
            undoData.buildRemoved[#undoData.buildRemoved + 1] = entity.marauthBuilderID
            seen[entity.marauthBuilderID] = true
        end
    end
end

--- Records successful native removal as an authored operation only in build mode.
---@param undoData table
---@param count number
function ADDON:PostUndo(undoData, count)
    if ( count < 1 or undoData.marauthBuildEntry or !BUILDER:IsBuilding(undoData.Owner) ) then
        return
    end

    local previousEntries = {}
    for _, entry in ipairs(BUILDER.layout.history) do
        previousEntries[entry.id] = true
    end

    local bPrevious = BUILDER.bReplayingUndo
    BUILDER.bReplayingUndo = true

    local bSuccess, reason = BUILDER:RunNativeCapture(undoData.Owner, nil, function()
        if ( #(undoData.buildRemoved or {}) > 0 ) then
            local bDeleted, errorMessage = BUILDER:DeleteSelection(undoData.Owner, undoData.buildRemoved)
            if ( !bDeleted ) then
                return false, errorMessage
            end
        end

        if ( !table.IsEmpty(undoData.buildTouched or {}) ) then
            return BUILDER:CaptureEdit(undoData.Owner, undoData.buildTouched, "Undo " .. tostring(undoData.Name), true)
        end

        return true
    end)

    BUILDER.bReplayingUndo = bPrevious

    local entries = {}
    for _, entry in ipairs(BUILDER.layout.history) do
        if ( !previousEntries[entry.id] ) then
            entries[#entries + 1] = entry
        end
    end

    if ( #entries > 0 ) then
        local inverse = table.Copy(entries[1])
        inverse.label = tostring(undoData.Name or "Sandbox operation")
        inverse.patch = {}
        local merged = {}

        for _, entry in ipairs(entries) do
            for _, change in ipairs(entry.patch) do
                local key = change.collection .. ":" .. change.id
                local previous = merged[key]

                if ( previous ) then
                    previous.after = istable(change.after) and table.Copy(change.after) or change.after
                else
                    local copy = table.Copy(change)
                    merged[key] = copy
                    inverse.patch[#inverse.patch + 1] = copy
                end
            end
        end

        for _, change in ipairs(inverse.patch) do
            change.before, change.after = change.after, change.before
        end

        local stack = BUILDER.redo[undoData.Owner:SteamID64()] or {}
        stack[#stack + 1] = inverse
        BUILDER.redo[undoData.Owner:SteamID64()] = stack
    end

    if ( !bSuccess and reason ) then
        BUILDER:Respond(undoData.Owner, false, reason)
    end
end

--- Begins an attributed tool action, including its existing connected endpoints.
---@param client Player
---@param trace table
---@param tool table
---@param button number
function BUILDER:BeginToolAction(client, trace, tool, button)
    if ( self.bRestoring ) then
        return
    end

    local entities = self:CollectActionEntities(trace.Entity)

    for _, object in pairs(tool.Objects or {}) do
        if ( IsValid(object.Ent) ) then
            self:CollectActionEntities(object.Ent, entities)
        end
    end

    local ids = {}
    for index, entity in pairs(entities) do
        if ( entity.marauthBuilderID ) then
            ids[index] = entity.marauthBuilderID
        end
    end

    self.toolAction = {
        client = client,
        entities = entities,
        ids = ids,
        mode = tool.Mode,
        button = button,
        created = {},
        nativeUndo = self:GetLatestNativeUndo(client),
    }
end

--- Returns the latest native undo record without assuming a compact stack.
---@param client Player
---@return table|nil
function BUILDER:GetLatestNativeUndo(client)
    local latest
    local highest = 0

    for index, entry in pairs(undo.GetTable()[client:UniqueID()] or {}) do
        if ( isnumber(index) and index > highest ) then
            highest = index
            latest = entry
        end
    end

    return latest
end

--- Tracks only synchronous tool-created entities rather than system spawns.
---@param entity Entity
function ADDON:OnEntityCreated(entity)
    if ( BUILDER.toolAction and !BUILDER.bRestoring ) then
        BUILDER.toolAction.created[#BUILDER.toolAction.created + 1] = entity
    end
end

--- Saves completed tool actions after their factories and deferred removals settle.
---@param bSuccess boolean
function BUILDER:EndToolAction(bSuccess)
    local action = self.toolAction
    self.toolAction = nil

    if ( !action or !bSuccess or !self:IsBuilding(action.client) ) then
        return
    end

    local bNativeUndo = self:GetLatestNativeUndo(action.client) != action.nativeUndo

    timer.Simple(action.mode == "remover" and 1.1 or 0, function()
        if ( !IsValid(action.client) or !self:IsBuilding(action.client) ) then
            return
        end

        for _, entity in ipairs(action.created) do
            if ( IsValid(entity) and !entity.marauthBuilderID and self:CanPersist(entity) ) then
                local bAdopted, reason = self:AdoptNativeSpawn(action.client, entity)
                if ( !bAdopted ) then
                    self:Respond(action.client, false, reason)
                end
            end
        end

        local removed = {}
        local seen = {}
        for index, entity in pairs(action.entities) do
            local id = action.ids[index]
            if ( !IsValid(entity) and id and self.layout.placements[id] and !seen[id] ) then
                removed[#removed + 1] = id
                seen[id] = true
            end
        end

        for _, entity in ipairs(action.created) do
            if ( IsValid(entity) and entity.marauthBuilderID ) then
                self:CollectActionEntities(entity, action.entities)
            end
        end

        if ( #removed > 0 ) then
            local bPrevious = self.bSkipNativeUndo
            self.bSkipNativeUndo = bPrevious or bNativeUndo

            local bDeleted, reason = self:RunNativeCapture(action.client, { toolMode = action.mode }, function()
                return self:DeleteSelection(action.client, removed)
            end)

            self.bSkipNativeUndo = bPrevious

            if ( !bDeleted ) then
                self:Respond(action.client, false, reason)
                return
            end
        end

        local bPrevious = self.bSkipNativeUndo
        self.bSkipNativeUndo = bPrevious or bNativeUndo

        local bCaptured, reason = self:RunNativeCapture(action.client, { toolMode = action.mode }, function()
            return self:CaptureEdit(action.client, action.entities, "Apply " .. tostring(action.mode), true)
        end)

        self.bSkipNativeUndo = bPrevious

        if ( !bCaptured and reason ) then
            self:Respond(action.client, false, reason)
        end
    end)
end

--- Captures context-property edits after the property receiver applies them.
---@param client Player
---@param entity Entity
---@param property string
function BUILDER:QueueProperty(client, entity, property)
    if ( self.bValidatingSandbox or !self:IsBuilding(client) or !IsValid(entity) or !entity.marauthBuilderID ) then
        return
    end

    local id = entity.marauthBuilderID

    timer.Simple(0, function()
        if ( !IsValid(client) or !self:IsBuilding(client) ) then
            return
        end

        self:RunNativeCapture(client, { property = property, editVariable = property == "editable variable" }, function()
            if ( IsValid(entity) ) then
                return self:CaptureEdit(client, { entity }, "Change " .. property, true)
            elseif ( property == "remove" ) then
                return self:DeleteSelection(client, { id })
            end

            return true
        end)
    end)
end
