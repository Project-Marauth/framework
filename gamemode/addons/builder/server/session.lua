local BUILDER = marauth.builder

BUILDER.entities = BUILDER.entities or {}
BUILDER.states = BUILDER.states or {}
BUILDER.redo = BUILDER.redo or {}
BUILDER.adapters = BUILDER.adapters or {}
BUILDER.constraints = BUILDER.constraints or {}

local MOVE_WARNING_INTERVAL = 5
local UNDO_MERGE_WINDOW = 1

--- Returns an empty authored layout for the active schema and map.
---@return table
function BUILDER:EmptyLayout()
    return {
        version = MARAUTH_BUILDER_VERSION,
        map = game.GetMap(),
        placements = {},
        constraints = {},
        layers = { base = { id = "base", name = "Base map", enabled = true } },
        groups = {},
        zones = {},
        environment = {},
        history = {},
        imports = {},
        revision = 0,
    }
end

--- Validates the durable layout shape before migrations or any replacement write.
---@param layout any
---@return boolean
function BUILDER:ValidateLayout(layout)
    if ( !istable(layout) or layout.version != MARAUTH_BUILDER_VERSION or layout.map != game.GetMap() ) then
        return false
    end

    for _, name in ipairs({ "placements", "constraints", "layers", "groups", "zones", "history", "imports" }) do
        if ( !istable(layout[name]) ) then
            return false
        end
    end

    if ( !istable(layout.layers.base) or layout.layers.base.enabled != true ) then
        return false
    end

    for _, name in ipairs({ "placements", "constraints", "layers", "groups", "zones" }) do
        for id, record in pairs(layout[name]) do
            if ( !isstring(id) or !istable(record) ) then
                return false
            end

            if ( name != "constraints" and record.id != id ) then
                return false
            end

            if ( name == "placements" and (!isstring(record.class) or !self:IsFiniteTransform(record.pos) or !self:IsFiniteTransform(record.ang)) ) then
                return false
            end

            if ( name == "layers" and !isbool(record.enabled) ) then
                return false
            end
        end
    end

    for _, entry in ipairs(layout.history) do
        if ( !istable(entry) or !isstring(entry.label) or !istable(entry.patch) ) then
            return false
        end

        for _, change in ipairs(entry.patch) do
            if ( !istable(change) or !istable(layout[change.collection]) or !isstring(change.id) ) then
                return false
            end

            if ( change.before != false and !istable(change.before) ) then
                return false
            end

            if ( change.after != false and !istable(change.after) ) then
                return false
            end
        end
    end

    return (layout.zoneSettings == nil or istable(layout.zoneSettings)) and (layout.environment == nil or istable(layout.environment))
end

--- Returns an authored event layer.
---@param id string
---@return table|nil
function BUILDER:GetLayer(id)
    return self.layout and self.layout.layers[id]
end

--- Returns whether a layer is enabled.
---@param id string
---@return boolean
function BUILDER:IsLayerEnabled(id)
    local layer = self:GetLayer(id or "base")
    return istable(layer) and layer.enabled == true
end

--- Resolves an explicit adapter or the authored world-weapon boundary.
---@param record table
---@return table|nil
function BUILDER:GetAdapter(record)
    if ( self.adapters[record.class] ) then
        return self.adapters[record.class]
    end

    if ( record.kind == "weapon" or self:GetWeaponDefinition(record) ) then
        return self.weaponAdapter
    end
end

--- Returns whether an entity is eligible for authored persistence.
---@param entity Entity
---@return boolean
---@return string|nil
function BUILDER:CanPersist(entity)
    if ( !IsValid(entity) or entity:IsWorld() or entity:IsPlayer() or entity:CreatedByMap() ) then
        return false, "@builder.server.entity.map_created"
    end

    if ( entity:IsConstraint() or self:IsInternalClass(entity:GetClass()) ) then
        return false, "@builder.server.entity.other_system"
    end

    if ( entity:IsWeapon() ) then
        local owner = entity:GetOwner()
        local parent = entity:GetParent()
        if ( IsValid(owner) or IsValid(parent) and (parent:IsPlayer() or parent:IsNPC() or parent.marauthBuildHelper) ) then
            return false, "@builder.server.entity.held_weapon"
        end
    end

    if ( entity.marauthBuildHelper or entity.DoNotDuplicate or entity.DisableDuplicator ) then
        return false, "@builder.server.entity.no_persistence"
    end

    return true
end

--- Returns the active builder protecting a record, independent of the acting player's mode.
---@param record table
---@return Player|nil
function BUILDER:GetProtector(record)
    if ( !istable(record) or !isstring(record.owner) or record.owner == "shared" ) then
        return nil
    end

    local owner = player.GetBySteamID64(record.owner)

    if ( IsValid(owner) and self:IsBuilding(owner) and self:GetState(owner).safety ) then
        return owner
    end
end

--- Validates a persistent edit against the current mode and owner protection.
---@param client Player
---@param record table
---@return boolean
---@return string|nil
function BUILDER:CanEditRecord(client, record)
    if ( !self:IsBuilding(client) ) then
        return false, "@builder.server.enter_build"
    end

    local protector = self:GetProtector(record)

    if ( IsValid(protector) and protector != client ) then
        return false, marauth.language:Pack("builder.server.safety_mode", protector:Nick())
    end

    if ( istable(record) and record.kind == "spawn" and !client:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) ) then
        return false, "@builder.server.restricted.spawn"
    end

    if ( istable(record) and record.kind == "npc" and !client:HasPrivilege(MARAUTH_PRIV_EDIT_NPCS) ) then
        return false, "@builder.server.restricted.npc"
    end

    if ( istable(record) and record.type and record.flags and !client:HasPrivilege(MARAUTH_PRIV_EDIT_ZONES) ) then
        return false, "@builder.server.restricted.zone"
    end

    return true
end

--- Checks an entity and its connected physical system before any Sandbox mutation.
---@param client Player
---@param entity Entity
---@return boolean
---@return string|nil
function BUILDER:CanManipulate(client, entity)
    if ( !IsValid(entity) ) then
        return true
    end

    local queue = { entity }
    local seen = {}
    local index = 1

    while ( index <= #queue ) do
        local target = queue[index]
        index = index + 1

        if ( !IsValid(target) or seen[target] or target.IsWorld and target:IsWorld() ) then
            continue
        end

        seen[target] = true

        local record = self.layout and self.layout.placements[target.marauthBuilderID]

        if ( target.marauthBuilderID and target.IsWeapon and target:IsWeapon() ) then
            local bEligible, errorMessage = self:CanPersist(target)
            if ( !bEligible ) then
                return false, errorMessage
            end
        end

        local protector = self:GetProtector(record)
        if ( IsValid(protector) and protector != client ) then
            return false, marauth.language:Pack("builder.server.safety_mode", protector:Nick())
        end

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

        if ( target.GetParent ) then
            local parent = target:GetParent()
            if ( IsValid(parent) and !seen[parent] ) then
                queue[#queue + 1] = parent
            end
        end

        for _, child in ipairs(target.GetChildren and target:GetChildren() or {}) do
            if ( !seen[child] ) then
                queue[#queue + 1] = child
            end
        end
    end

    return true
end

--- Tells a World Builder why a saved object refused to move, at most every few seconds, because the physics gun asks again on every tick it stays aimed.
---@param client Player
function BUILDER:WarnMoveLocked(client)
    local state = self:GetState(client)
    if ( !self:CanUse(client) or CurTime() < (state.nextMoveWarning or 0) ) then
        return
    end

    state.nextMoveWarning = CurTime() + MOVE_WARNING_INTERVAL
    self:Respond(client, false, "@builder.server.enter_build_move")
end

--- Checks whether Sandbox gear may move an entity. Saved placements only move through Build Mode, whoever is asking, and the rule reaches across constraints and parents because moving a temporary prop drags whatever it is attached to.
---@param client Player
---@param entity Entity
---@return boolean
function BUILDER:CanMove(client, entity)
    if ( !self:CanManipulate(client, entity) ) then
        return false
    end

    if ( !self.layout or self:IsBuilding(client) ) then
        return true
    end

    for _, target in pairs(self:CollectActionEntities(entity)) do
        if ( self.layout.placements[target.marauthBuilderID] ) then
            self:WarnMoveLocked(client)
            return false
        end
    end

    return true
end

--- Checks whether a player may lift an entity by hand. Scripted entities are exempt: a crate a worker hauls to a machine is gameplay, and the entity's own rules decide who may carry it.
---@param client Player
---@param entity Entity
---@return boolean
function BUILDER:CanCarry(client, entity)
    return IsValid(entity) and entity:IsScripted() or self:CanMove(client, entity)
end

--- Captures only serializable authored state, excluding gameplay inventory and health.
---@param entity Entity
---@param previous? table
---@return table|nil
---@return string|nil
function BUILDER:Capture(entity, previous)
    local bAllowed, reason = self:CanPersist(entity)
    if ( !bAllowed ) then
        return nil, reason
    end

    duplicator.SetLocalPos(vector_origin)
    duplicator.SetLocalAng(angle_zero)
    local bSuccess, data = pcall(duplicator.CopyEntTable, entity)
    if ( !bSuccess or !istable(data) ) then
        return nil, "@builder.server.entity.serialize_failed"
    end

    local record = previous and table.Copy(previous) or {}
    record.id = record.id or self:NewID()
    record.class = entity:GetClass()

    if ( entity:IsWeapon() ) then
        record.kind = "weapon"
    end

    record.model = entity:GetModel()
    record.pos = entity:GetPos()
    record.ang = entity:GetAngles()
    record.name = record.name or entity.PrintName or record.class
    record.dupe = self:DecodeValue(self:EncodeValue(data))
    record.dupe.Health = nil
    record.dupe.CurHealth = nil
    record.dupe.MaxHealth = nil
    record.dupe.Persistent = nil
    record.dupe.MapCreationID = nil
    record.dupe.marauth = nil
    record.dupe.marauthBuilderID = nil
    record.dupe.marauthScenery = nil
    record.dupe.inventory = nil
    record.dupe.storage = nil
    record.dupe.lootableKey = nil
    record.dupe.lootTypeID = nil
    local parent = entity:GetParent()
    record.parent = IsValid(parent) and parent.marauthBuilderID or nil
    record.appearance = {
        skin = entity:GetSkin(),
        color = entity:GetColor(),
        material = entity:GetMaterial(),
        scale = entity:GetModelScale(),
        collisionGroup = entity:GetCollisionGroup(),
        bodygroups = {},
        submaterials = {},
    }

    for i = 0, entity:GetNumBodyGroups() - 1 do
        record.appearance.bodygroups[i] = entity:GetBodygroup(i)
    end

    for i = 0, #entity:GetMaterials() - 1 do
        record.appearance.submaterials[i] = entity:GetSubMaterial(i)
    end

    local physics = entity:GetPhysicsObject()
    record.frozen = IsValid(physics) and !physics:IsMotionEnabled() or false

    if ( isstring(entity.lootableKey) ) then
        record.storageKey = previous and previous.storageKey or entity.lootableKey
    end

    if ( isstring(entity.lootType) ) then
        record.lootType = entity.lootType
    end

    if ( istable(entity.lootOverrides) ) then
        record.lootOverrides = table.Copy(entity.lootOverrides)
    end

    if ( isstring(entity.resourceType) ) then
        record.config = record.config or {}
        record.config.resourceType = entity.resourceType
    end

    if ( record.class == "marauth_npc" and marauth.npc ) then
        local npcID = entity:GetSyncVar("npcId")
        local npcRecord = marauth.npc:Get(npcID)

        if ( !istable(npcRecord) ) then
            return nil, "@builder.server.npc.no_definition"
        end

        record.kind = "npc"
        record.npcID = npcID
        record.config = self:DecodeValue(self:EncodeValue(npcRecord))
    end

    local adapter = self:GetAdapter(record)

    if ( adapter and adapter.Capture ) then
        local bCaptured, errorMessage = pcall(adapter.Capture, entity, record)
        if ( !bCaptured ) then
            return nil, tostring(errorMessage)
        end
    end

    if ( entity.GetBuildData ) then
        local bCaptured, config = pcall(entity.GetBuildData, entity)
        if ( !bCaptured ) then
            return nil, "@builder.server.entity.adapter_failed"
        end

        record.buildData = self:DecodeValue(self:EncodeValue(config))
    end

    return record
end

--- Queues an edit for periodic persistence or writes an explicit verified checkpoint.
---@param before? table
---@param entry? table
---@return boolean
function BUILDER:Save(before, entry)
    if ( !self.layout or self.readOnly ) then
        return false
    end

    if ( before and entry ) then
        return self:SaveJournal(before, entry)
    end

    if ( !self:FlushJournal() ) then
        return false
    end

    local path = self:GetSessionPath()
    local staging = path .. ".pending.json"
    local encoded = self:EncodeValue(self.layout)

    if ( !marauth.util:WriteJSON(staging, encoded) ) then
        return false
    end

    local verified = marauth.util:ReadJSON(staging, true)
    if ( !verified or !self:ValuesEqual(encoded, verified) ) then
        return false
    end

    local previousRevision = 0
    if ( file.Exists(path, "DATA") ) then
        local last = marauth.util:ReadJSON(path, true)
        if ( !last or !marauth.util:WriteJSON(path .. ".previous.json", last) ) then
            return false
        end

        previousRevision = last.revision or 0
    end

    file.Delete(path)
    file.Rename(staging, path)
    local saved = marauth.util:ReadJSON(path, true)
    self.saveStatus = saved and self:ValuesEqual(encoded, saved) and "@builder.server.save.saved" or "@builder.server.save.failed"

    if ( self.saveStatus != "@builder.server.save.saved" ) then
        local previous = marauth.util:ReadJSON(path .. ".previous.json", true)
        if ( previous ) then
            marauth.util:WriteJSON(path, previous)
        end
    end

    if ( self.saveStatus == "@builder.server.save.saved" ) then
        timer.Remove("marauth.builder.checkpoint:" .. self:GetSessionPath())
        self.checkpointRevision = self.layout.revision or 0
        self.savedRevision = self.checkpointRevision
        self.lastCheckpointTime = os.time()
        self:PruneJournal(previousRevision)
    end

    return self.saveStatus == "@builder.server.save.saved"
end

--- Returns a patch between two authored layout states for history and undo.
---@param before table
---@param after table
---@return table
function BUILDER:BuildPatch(before, after)
    local patch = {}

    for _, collection in ipairs({ "placements", "constraints", "layers", "groups", "zones", "zoneSettings", "environment" }) do
        local keys = {}

        for id in pairs(before[collection] or {}) do
            keys[id] = true
        end

        for id in pairs(after[collection] or {}) do
            keys[id] = true
        end

        for id in pairs(keys) do
            local previous = before[collection] and before[collection][id]
            local current = after[collection] and after[collection][id]

            if ( !self:ValuesEqual(previous, current) ) then
                patch[#patch + 1] = { collection = collection, id = id, before = previous and table.Copy(previous) or false, after = current and table.Copy(current) or false }
            end
        end
    end

    return patch
end

--- Projects only changed zone and spawn collections without sampling gameplay entities.
---@param patch? table
function BUILDER:RefreshDerived(patch)
    local bZones = patch == nil or self.bEditorZonesInvalidated == true
    local bSpawns = patch == nil
    local bEnvironment = patch == nil
    self.bEditorZonesInvalidated = false

    for _, change in ipairs(patch or {}) do
        bEnvironment = bEnvironment or change.collection == "environment"
        bZones = bZones or change.collection == "zones" or change.collection == "zoneSettings" or change.collection == "layers"
        bSpawns = bSpawns or change.collection == "layers" or change.collection == "placements" and ((istable(change.before) and change.before.kind == "spawn") or (istable(change.after) and change.after.kind == "spawn"))
    end

    if ( bZones and marauth.zone and marauth.zone.LoadLayout ) then
        marauth.zone:LoadLayout()
    end

    if ( bSpawns and self.SyncSpawnRegistry ) then
        self:SyncSpawnRegistry()
    end

    if ( bEnvironment ) then
        self:PublishEnvironment()
    end
end

--- Returns whether a placement is active in a particular authored layout.
---@param layout table
---@param record? table|boolean
---@return boolean
function BUILDER:IsPlacementActive(layout, record)
    local layer = istable(record) and layout.layers[record.layer or "base"]
    return layer and layer.enabled == true or false
end

--- Separates authored configuration from transforms and duplicator physics anchors.
---@param record table
---@return table
function BUILDER:GetAuthoredSettings(record)
    local settings = {
        class = record.class,
        model = record.model,
        appearance = record.appearance,
        config = record.config,
        buildData = record.buildData,
        parent = record.parent,
        keyvalues = record.keyvalues,
        storageKey = record.storageKey,
        lootType = record.lootType,
        lootOverrides = record.lootOverrides,
    }

    if ( istable(record.dupe) ) then
        settings.dupe = table.Copy(record.dupe)
        settings.dupe.Pos = nil
        settings.dupe.Angle = nil

        for _, physics in pairs(settings.dupe.PhysicsObjects or {}) do
            physics.Pos = nil
            physics.Angle = nil
            physics.Frozen = nil
            physics.Sleep = nil
        end
    end

    return settings
end

--- Returns authored bone transforms without unrelated duplicator configuration.
---@param record table
---@return table
function BUILDER:GetAuthoredPhysics(record)
    local physics = {}

    for index, bone in pairs(record.dupe and record.dupe.PhysicsObjects or {}) do
        physics[index] = { pos = bone.Pos, ang = bone.Angle, frozen = bone.Frozen }
    end

    return physics
end

--- Returns a record's duplicator data without its transforms, so a move compares equal to the object it moved.
---@param dupe? table
---@return table|nil
function BUILDER:GetDupeState(dupe)
    if ( !istable(dupe) ) then
        return dupe
    end

    local state = table.Copy(dupe)
    state.Pos = nil
    state.Angle = nil

    for _, physics in pairs(state.PhysicsObjects or {}) do
        physics.Pos = nil
        physics.Angle = nil
        physics.Frozen = nil
        physics.Sleep = nil
    end

    return state
end

--- Returns whether two records differ in duplicator state that a live entity cannot take without being spawned again.
---@param old? table|boolean
---@param record table
---@return boolean
function BUILDER:HasDupeStateChanged(old, record)
    if ( !istable(old) ) then
        return true
    end

    return !self:ValuesEqual(self:GetDupeState(old.dupe), self:GetDupeState(record.dupe))
end

--- Puts each physics bone of a live entity where the record holds it, so an undone move restores a ragdoll's pose and not only its root.
---@param entity Entity
---@param record table
function BUILDER:ApplyPhysicsPose(entity, record)
    local data = record.dupe
    if ( !istable(data) or !istable(data.PhysicsObjects) or entity:GetPhysicsObjectCount() < 2 ) then
        return
    end

    local origin = data.Pos or record.pos
    local orientation = data.Angle or record.ang or angle_zero

    for index, bone in pairs(data.PhysicsObjects) do
        local physics = entity:GetPhysicsObjectNum(tonumber(index) or -1)
        if ( !IsValid(physics) or !isvector(bone.Pos) or !isangle(bone.Angle) ) then
            continue
        end

        local pos, ang = WorldToLocal(bone.Pos, bone.Angle, origin, orientation)
        pos, ang = LocalToWorld(pos, ang, record.pos, record.ang or angle_zero)
        physics:SetPos(pos)
        physics:SetAngles(ang)
        physics:Wake()
    end
end

--- Points native undo entries that named a placement's previous entity at its replacement, so undoing the original spawn still removes the object after Build Mode spawned it again.
---@param previous? Entity
---@param entity Entity
function BUILDER:RetargetNativeUndo(previous, entity)
    if ( previous == nil or rawequal(previous, entity) ) then
        return
    end

    for _, stack in pairs(undo.GetTable()) do
        for _, nativeEntry in pairs(stack) do
            if ( !istable(nativeEntry) or !istable(nativeEntry.Entities) ) then
                continue
            end

            for key, value in pairs(nativeEntry.Entities) do
                if ( rawequal(value, previous) ) then
                    nativeEntry.Entities[key] = entity
                end
            end
        end
    end
end

--- Revalidates the Sandbox tool surface used to author a recorded operation.
---@param client Player
---@param operation? table
---@param entity? Entity
---@return boolean
function BUILDER:CanUseRecordedTool(client, operation, entity)
    if ( !client:HasPrivilege(MARAUTH_PRIV_TOOLGUN) ) then
        return false
    end

    local mode = operation and operation.toolMode or "duplicator"
    local group = client:GetUsergroupData()
    if ( group and group.CanUseTool and !group:CanUseTool(mode) ) then
        return false
    end

    if ( IsValid(entity) ) then
        local trace = { Entity = entity, HitPos = entity:GetPos(), HitNormal = Vector(0, 0, 1), Hit = true }
        local tool = client.GetTool and client:GetTool(mode)
        return hook.Run("CanTool", client, trace, mode, tool, 1) != false
    end

    return true
end

--- Validates physical effects independently of group names and other layout metadata.
---@param client Player
---@param before table
---@param patch table
---@param operation? table
---@return boolean
---@return string|nil
---@return table|nil relationships
function BUILDER:ValidateSandboxEffects(client, before, patch, operation)
    local bNative = self.nativeCaptureClient == client and !(operation and operation.bRecorded)
    local recreated = {}
    local removed = {}
    local changedConstraints = {}

    for _, change in ipairs(patch) do
        if ( change.collection == "placements" ) then
            local old = change.before
            local record = change.after

            if ( old != false and record != false and record.kind != "spawn" and !bNative ) then
                local entity = self.entities[change.id]
                local bMoved = !self:ValuesEqual(old.pos, record.pos) or !self:ValuesEqual(old.ang, record.ang) or (old.frozen != false) != (record.frozen != false)
                local bPhysicsMoved = old.dupe and record.dupe and !self:ValuesEqual(self:GetAuthoredPhysics(old), self:GetAuthoredPhysics(record))
                local bVariable = operation and operation.editVariable and client:HasPrivilege(MARAUTH_PRIV_EDIT_VARIABLE)
                if ( bVariable and IsValid(entity) and entity.CanEditVariables ) then
                    bVariable = entity:CanEditVariables(client) != false
                end

                local bTool = operation and isstring(operation.toolMode) and self:CanUseRecordedTool(client, operation, entity)

                if ( bMoved or bPhysicsMoved ) then
                    local bPhysgun = client:HasPrivilege(MARAUTH_PRIV_PHYSGUN) and (!IsValid(entity) or hook.Run("PhysgunPickup", client, entity) != false)
                    if ( !bPhysgun and !bTool and !bVariable ) then
                        return false, "@builder.server.requires_physgun"
                    end
                end

                if ( !self:ValuesEqual(self:GetAuthoredSettings(old), self:GetAuthoredSettings(record)) ) then
                    local property = operation and operation.property or "marauth_build"
                    local bProperty = client:HasPrivilege(MARAUTH_PRIV_PROPERTY) and (!IsValid(entity) or hook.Run("CanProperty", client, property, entity) != false)
                    if ( !bProperty and !bVariable and !bTool ) then
                        return false, "@builder.server.requires_properties"
                    end
                end
            end

            if ( record != false and record.kind != "spawn" and self:IsPlacementActive(self.layout, record) and (old == false or !self:IsPlacementActive(before, old) or self:HasDupeStateChanged(old, record) or !self:ValuesEqual(old.config, record.config) or !self:ValuesEqual(old.buildData, record.buildData) or !IsValid(self.entities[change.id]) and self:HasPlacementChanges(old, record)) ) then
                recreated[change.id] = !(bNative and self.liveCaptured and self.liveCaptured[change.id])
            end
        elseif ( change.collection == "constraints" ) then
            changedConstraints[change.id] = change
        end
    end

    for id, old in pairs(before.placements) do
        local record = self.layout.placements[id]
        local bInactive = self:IsPlacementActive(before, old) and !self:IsPlacementActive(self.layout, record)

        if ( !record or bInactive ) then
            removed[id] = true
            local entity = self.entities[id]
            if ( old.kind != "spawn" and !bNative and (!client:HasPrivilege(MARAUTH_PRIV_PROPERTY) or IsValid(entity) and hook.Run("CanProperty", client, "remove", entity) == false) ) then
                return false, "@builder.server.requires_remove"
            end
        elseif ( !self:IsPlacementActive(before, old) and self:IsPlacementActive(self.layout, record) ) then
            recreated[id] = true
        end
    end

    for _, change in pairs(changedConstraints) do
        local bIncidentRemoval = false

        for _, spec in ipairs({ change.before, change.after }) do
            for _, endpoint in pairs(istable(spec) and spec.Entity or {}) do
                if ( endpoint.World ) then
                    continue
                end

                local record = self.layout.placements[endpoint.Index] or before.placements[endpoint.Index]
                local bAllowed, reason = self:CanEditRecord(client, record)
                if ( !bAllowed ) then
                    return false, reason
                end

                bAllowed, reason = self:CanManipulate(client, self.entities[endpoint.Index])
                if ( !bAllowed ) then
                    return false, reason
                end

                if ( !bNative and change.after != false and !self:CanUseRecordedTool(client, operation, self.entities[endpoint.Index]) ) then
                    return false, "@builder.server.toolgun_rejects"
                end

                bIncidentRemoval = bIncidentRemoval or removed[endpoint.Index] == true
            end
        end

        if ( !bNative and !(change.after == false and bIncidentRemoval) and !self:CanUseRecordedTool(client, operation) ) then
            return false, "@builder.server.requires_toolgun_edit"
        end
    end

    local relationships = {}

    for id, spec in pairs(self.layout.constraints) do
        local bRestore = changedConstraints[id] != nil
        local bAvailable = true

        for _, endpoint in pairs(spec.Entity or {}) do
            if ( endpoint.World ) then
                continue
            end

            bRestore = bRestore or recreated[endpoint.Index] == true

            if ( !self:IsPlacementActive(self.layout, self.layout.placements[endpoint.Index]) ) then
                bAvailable = false
            end
        end

        if ( bRestore and bAvailable and !(bNative and IsValid(self.capturedConstraints and self.capturedConstraints[id])) ) then
            if ( !self:CanUseRecordedTool(client, operation) ) then
                return false, "@builder.server.requires_toolgun_restore"
            end

            for _, endpoint in pairs(spec.Entity or {}) do
                if ( !endpoint.World and !self:CanUseRecordedTool(client, operation, self.entities[endpoint.Index]) ) then
                    return false, "@builder.server.toolgun_rejects"
                end
            end

            relationships[id] = spec
        end
    end

    return true, nil, relationships
end

--- Revalidates authored zone defaults while ignoring their record metadata.
---@param record table
---@return boolean
---@return string|nil
function BUILDER:ValidateZoneSettings(record)
    for key, value in pairs(record) do
        if ( key == "id" or key == "name" or key == "owner" or key == "layer" ) then
            continue
        end

        local bAllowed, reason = marauth.zone:ValidateSetting(key, value)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    return true
end

--- Revalidates every affected group member before replaying an editor grouping transaction.
---@param client Player
---@param before table
---@param patch table
---@param operation? table
---@return boolean
---@return string|nil
function BUILDER:ValidateRecordedEditorGroups(client, before, patch, operation)
    if ( !operation or !operation.bRecorded or operation.editorAction != "group" ) then
        return true
    end

    local groups = {}
    for _, change in ipairs(patch) do
        if ( change.collection == "groups" ) then
            groups[change.id] = true
        elseif ( change.collection == "placements" or change.collection == "zones" ) then
            for _, record in ipairs({ change.before, change.after }) do
                if ( istable(record) and record.group ) then
                    groups[record.group] = true
                end
            end
        end
    end

    local seen = {}
    for _, layout in ipairs({ before, self.layout }) do
        for _, collection in ipairs({ "placements", "zones" }) do
            for id, record in pairs(layout[collection] or {}) do
                if ( !record.group or !groups[record.group] ) then
                    continue
                end

                local key = collection .. ":" .. id
                if ( seen[key] and self:ValuesEqual(seen[key], record) ) then
                    continue
                end

                local bAllowed, reason = self:CanEditRecord(client, record)
                if ( !bAllowed ) then
                    return false, reason
                end

                if ( self.ValidateEditorOperation ) then
                    bAllowed, reason = self:ValidateEditorOperation(record, client, "group", {})
                    if ( !bAllowed ) then
                        return false, reason
                    end
                end

                seen[key] = record
            end
        end
    end

    return true
end

--- Validates a prepared patch without changing live entities or writing its layout.
---@param client Player
---@param before table
---@param patch table
---@param operation? table
---@return boolean
---@return string|nil
function BUILDER:ValidatePreparedPatch(client, before, patch, operation)
    local bGroupsAllowed, groupReason = self:ValidateRecordedEditorGroups(client, before, patch, operation)
    if ( !bGroupsAllowed ) then
        return false, groupReason
    end

    local bEffectsAllowed, effectsReason, relationships = self:ValidateSandboxEffects(client, before, patch, operation)
    if ( !bEffectsAllowed ) then
        return false, effectsReason
    end

    local created = {}
    local spawnRecords = {}

    for i = 1, #patch do
        local change = patch[i]
        local record = change.before != false and change.before or change.after
        local bAllowed, errorMessage = self:CanEditRecord(client, record)

        if ( !bAllowed ) then
            return false, errorMessage
        end

        if ( operation and operation.bRecorded and operation.editorAction and self.ValidateEditorOperation and (change.collection == "placements" or change.collection == "zones") ) then
            local proposed = change.after != false and change.after or change.before
            local previous = change.before != false and change.before or nil
            local action = operation.editorAction
            if ( change.after == false ) then
                action = "delete"
            elseif ( change.before == false ) then
                action = "create"
            end

            bAllowed, errorMessage = self:ValidateEditorOperation(proposed, client, action, {}, previous)
            if ( !bAllowed ) then
                return false, errorMessage
            end
        end

        if ( change.collection == "zones" or change.collection == "zoneSettings" ) then
            if ( !client:HasPrivilege(MARAUTH_PRIV_EDIT_ZONES) ) then
                return false, "@builder.server.restricted.zone"
            end

            if ( change.after != false and marauth.zone ) then
                if ( change.collection == "zones" ) then
                    bAllowed, errorMessage = marauth.zone:ValidateSpec(change.after)
                else
                    bAllowed, errorMessage = self:ValidateZoneSettings(change.after)
                end

                if ( !bAllowed ) then
                    return false, errorMessage
                end
            end
        elseif ( change.collection == "placements" ) then
            bAllowed, errorMessage = self:CanManipulate(client, self.entities[change.id])
            if ( !bAllowed ) then
                return false, errorMessage
            end

            local replacement = change.after
            local old = change.before
            local bRecreate = replacement != false and self:IsLayerEnabled(replacement.layer) and (old == false or !self:IsPlacementActive(before, old) or self:HasDupeStateChanged(old, replacement) or !self:ValuesEqual(old.config, replacement.config) or !self:ValuesEqual(old.buildData, replacement.buildData) or !IsValid(self.entities[change.id]) and self:HasPlacementChanges(old, replacement))

            local bCaptured = self.nativeCaptureClient == client and !(operation and operation.bRecorded) and self.liveCaptured and self.liveCaptured[change.id]
            if ( bRecreate and replacement.kind != "spawn" and !bCaptured and (old != false or !IsValid(self.entities[change.id])) ) then
                bAllowed, errorMessage = self:CanSpawnRecord(client, replacement)
                if ( !bAllowed ) then
                    return false, errorMessage
                end

                if ( !IsValid(self.entities[change.id]) ) then
                    created[change.id] = true
                    spawnRecords[#spawnRecords + 1] = replacement
                end
            end
        end

        if ( change.collection == "layers" ) then
            bAllowed, errorMessage = self:CanEditLayer(client, change.id)
            if ( !bAllowed ) then
                return false, errorMessage
            end

            if ( change.after != false and change.after.enabled ) then
                for _, affected in pairs(self.layout.placements) do
                    if ( (affected.layer or "base") != change.id or affected.kind == "spawn" or IsValid(self.entities[affected.id]) or created[affected.id] ) then
                        continue
                    end

                    bAllowed, errorMessage = self:CanSpawnRecord(client, affected)
                    if ( !bAllowed ) then
                        return false, errorMessage
                    end

                    created[affected.id] = true
                    spawnRecords[#spawnRecords + 1] = affected
                end
            end
        elseif ( change.collection == "constraints" ) then
            for _, endpoint in pairs(record.Entity or {}) do
                local affected = before.placements[endpoint.Index] or self.layout.placements[endpoint.Index]
                if ( affected ) then
                    bAllowed, errorMessage = self:CanEditRecord(client, affected)
                    if ( !bAllowed ) then
                        return false, errorMessage
                    end

                    bAllowed, errorMessage = self:CanManipulate(client, self.entities[affected.id])
                    if ( !bAllowed ) then
                        return false, errorMessage
                    end
                end
            end
        end
    end

    local bWithinLimits, limitReason = self:CanSpawnBatch(client, spawnRecords, relationships)
    if ( !bWithinLimits ) then
        return false, limitReason
    end

    return true
end

--- Copies mutable authored state while retaining immutable history entries without duplicating their payloads.
---@return table
function BUILDER:CopyLayoutForEdit()
    local authored = {}
    for key, value in pairs(self.layout) do
        if ( key != "history" ) then
            authored[key] = value
        end
    end

    local result = table.Copy(authored)
    result.history = {}
    for index, entry in ipairs(self.layout.history) do
        result.history[index] = entry
    end

    return result
end

--- Applies one validated edit immediately and queues its persistence independently of live entities, then fires `OnBuilderCommitted(client, entry)` with the edit as written to the layout history.
---@param client Player
---@param label string
---@param mutation function
---@param operation? table Server-recorded authoring context.
---@return boolean
---@return string|nil
function BUILDER:Commit(client, label, mutation, operation)
    if ( !self:IsBuilding(client) ) then
        return false, "@builder.server.enter_build"
    end

    if ( !self.layout or self.readOnly ) then
        return false, "@builder.server.layout_unavailable_preserved"
    end

    local before = self.layout
    self.layout = self:CopyLayoutForEdit()
    local bCalled, bSuccess, reason = pcall(mutation, self.layout)

    if ( !bCalled or bSuccess == false ) then
        self.layout = before
        return false, bCalled and reason or tostring(bSuccess)
    end

    local patch = self:BuildPatch(before, self.layout)
    if ( #patch == 0 ) then
        self.layout = before
        return true
    end

    operation = operation or self.nativeOperation
    local bPreviousValidation = self.bValidatingSandbox
    self.bValidatingSandbox = true
    local bValidated, bAllowed, errorMessage = pcall(self.ValidatePreparedPatch, self, client, before, patch, operation)
    self.bValidatingSandbox = bPreviousValidation

    if ( !bValidated or !bAllowed ) then
        self.layout = before
        return false, bValidated and errorMessage or tostring(bAllowed)
    end

    local entry = { id = self:NewID(), actor = client:SteamID64(), name = client:Nick(), time = os.time(), label = label, patch = patch }
    if ( operation ) then
        entry.operation = {
            toolMode = isstring(operation.toolMode) and operation.toolMode or nil,
            property = isstring(operation.property) and operation.property or nil,
            editVariable = operation.editVariable == true or nil,
            editorAction = isstring(operation.editorAction) and operation.editorAction or nil,
        }
    end

    self.layout.history[#self.layout.history + 1] = entry
    self.layout.revision = (before.revision or 0) + 1

    if ( !self:Save(before, entry) ) then
        self.layout = before
        self.saveStatus = "@builder.server.save.failed"

        if ( self.SyncAll ) then
            self:SyncAll()
        end

        return false, "@builder.server.commit_save_failed"
    end

    if ( !self.bReplayingUndo ) then
        self.redo[client:SteamID64()] = {}

        if ( !self.bSkipNativeUndo ) then
            self:RegisterUndo(client, entry)
        end
    end

    local affectedPlacements

    if ( self.InvalidateEditorTokens ) then
        affectedPlacements = self:InvalidateEditorTokens(patch)
    end

    self:ApplyChanges(before, patch)
    self:RefreshDerived(patch)

    if ( self.SyncAll ) then
        self:SyncAll(patch, affectedPlacements)
    end

    hook.Run("OnBuilderCommitted", client, entry)

    if ( table.Count(self.restoreErrors or {}) > 0 ) then
        return true, "@builder.server.layout_applied_partial"
    end

    return true
end

--- Returns whether a later edit has already changed what a history entry would restore, so replaying it can never succeed.
---@param entry table
---@param bForward boolean
---@return boolean
function BUILDER:IsReplayStale(entry, bForward)
    for _, change in ipairs(entry.patch) do
        local current = self.layout[change.collection] and self.layout[change.collection][change.id]
        local expected = bForward and change.before or change.after

        if ( !self:ValuesEqual(current or false, expected) ) then
            return true
        end
    end

    return false
end

--- Checks native undo conflicts and ownership without consuming an undo entry.
---@param client Player
---@param entry table
---@param bForward boolean
---@return boolean
---@return string|nil
function BUILDER:CanReplay(client, entry, bForward)
    if ( !self:IsBuilding(client) or !self.layout or self.readOnly ) then
        return false, "@builder.server.enter_build_writable"
    end

    for _, change in ipairs(entry.patch) do
        local current = self.layout[change.collection] and self.layout[change.collection][change.id]
        local expected = change.after
        local replacement = change.before
        if ( bForward ) then
            expected = change.before
            replacement = change.after
        end

        if ( !self:ValuesEqual(current or false, expected) ) then
            return false, "@builder.server.conflict_restore"
        end

        local bAllowed, reason = self:CanEditRecord(client, current or replacement)
        if ( !bAllowed ) then
            return false, reason
        end

        if ( change.collection == "placements" ) then
            bAllowed, reason = self:CanManipulate(client, self.entities[change.id])
            if ( !bAllowed ) then
                return false, reason
            end
        elseif ( change.collection == "layers" ) then
            bAllowed, reason = self:CanEditLayer(client, change.id)
            if ( !bAllowed ) then
                return false, reason
            end
        end
    end

    local before = self.layout
    local candidate = table.Copy(before)
    for _, change in ipairs(entry.patch) do
        local replacement = change.before
        if ( bForward ) then
            replacement = change.after
        end

        candidate[change.collection] = candidate[change.collection] or {}
        candidate[change.collection][change.id] = replacement != false and table.Copy(replacement) or nil
    end

    local patch = self:BuildPatch(before, candidate)
    self.layout = candidate
    local bPreviousValidation = self.bValidatingSandbox
    self.bValidatingSandbox = true
    local bCalled, bAllowed, reason = pcall(self.ValidatePreparedPatch, self, client, before, patch, self:GetRecordedOperation(entry))
    self.bValidatingSandbox = bPreviousValidation
    self.layout = before

    if ( !bCalled ) then
        return false, tostring(bAllowed)
    end

    return bAllowed, reason
end

--- Marks recorded operations so completed native capture authority cannot authorize their replay.
---@param entry table
---@return table
function BUILDER:GetRecordedOperation(entry)
    local operation = istable(entry.operation) and table.Copy(entry.operation) or {}
    operation.bRecorded = true

    return operation
end

--- Validates all records and conflict checks before applying a history patch.
---@param client Player
---@param entry table
---@param bForward boolean
---@return boolean
---@return string|nil
function BUILDER:Replay(client, entry, bForward)
    local bAllowed, reason = self:CanReplay(client, entry, bForward)
    if ( !bAllowed ) then
        return false, reason
    end

    return self:Commit(client, (bForward and "Redo " or "Restore ") .. entry.label, function(layout)
        for _, change in ipairs(entry.patch) do
            layout[change.collection] = layout[change.collection] or {}
            local current = layout[change.collection][change.id]
            local expected = change.after
            local replacement = change.before
            if ( bForward ) then
                expected = change.before
                replacement = change.after
            end

            if ( !self:ValuesEqual(current or false, expected) ) then
                return false, "@builder.server.conflict_restore"
            end

            local bEditable, errorMessage = self:CanEditRecord(client, current or replacement)
            if ( !bEditable ) then
                return false, errorMessage
            end

            layout[change.collection][change.id] = replacement != false and table.Copy(replacement) or nil
        end
    end, self:GetRecordedOperation(entry))
end

--- Replays native history through its current owner without retaining a disconnected player entity.
---@param undoData table
---@param entry table
---@return boolean
function BUILDER:RunUndo(undoData, entry)
    local client = undoData.Owner
    if ( !IsValid(client) or client:SteamID64() != entry.actor ) then
        return false
    end

    local account = client:SteamID64()
    local bPrevious = self.bReplayingUndo
    self.bReplayingUndo = true
    local bCalled, bSuccess, reason = pcall(self.Replay, self, client, entry, false)
    self.bReplayingUndo = bPrevious

    if ( !bCalled or !bSuccess ) then
        self:Respond(client, false, marauth.language:Pack("builder.server.skipped_undo", tostring(entry.label)))
        self:Respond(client, false, tostring(bCalled and reason or bSuccess))
        return false
    end

    local stack = self.redo[account] or {}
    stack[#stack + 1] = entry
    self.redo[account] = stack

    return true
end

--- Returns whether two layout edits touch any of the same records.
---@param first table
---@param second table
---@return boolean
function BUILDER:PatchesOverlap(first, second)
    local keys = {}
    for _, change in ipairs(first.patch) do
        keys[change.collection .. ":" .. change.id] = true
    end

    for _, change in ipairs(second.patch) do
        if ( keys[change.collection .. ":" .. change.id] ) then
            return true
        end
    end

    return false
end

--- Folds a later edit into an earlier one, so undo returns every record to where the earlier edit found it in one step.
---@param previous table
---@param entry table
---@return table
function BUILDER:MergeUndoEntries(previous, entry)
    local merged = table.Copy(previous)
    local lookup = {}

    for _, change in ipairs(merged.patch) do
        lookup[change.collection .. ":" .. change.id] = change
    end

    for _, change in ipairs(entry.patch) do
        local existing = lookup[change.collection .. ":" .. change.id]
        if ( existing ) then
            existing.after = istable(change.after) and table.Copy(change.after) or change.after
        else
            merged.patch[#merged.patch + 1] = table.Copy(change)
        end
    end

    return merged
end

--- Adds layout edits to Garry's Mod's existing per-player undo stack.
---@param client Player
---@param entry table
function BUILDER:RegisterUndo(client, entry)
    if ( !IsValid(client) ) then
        return
    end

    local latest = self:GetLatestNativeUndo(client)
    local previous = latest and latest.marauthBuildEntry
    if ( istable(previous) and previous.actor == entry.actor and CurTime() - (latest.marauthBuildTime or 0) < UNDO_MERGE_WINDOW and self:PatchesOverlap(previous, entry) ) then
        latest.marauthBuildEntry = self:MergeUndoEntries(previous, entry)
        latest.marauthBuildTime = CurTime()
        return
    end

    undo.Create("Build Mode: " .. entry.label)
    undo.SetPlayer(client)

    undo.AddFunction(function(undoData)
        return self:RunUndo(undoData, undoData.marauthBuildEntry or entry)
    end)

    undo.Finish(entry.label)
    local nativeEntry = self:GetLatestNativeUndo(client)
    if ( nativeEntry and nativeEntry != latest ) then
        nativeEntry.marauthBuildEntry = entry
        nativeEntry.marauthBuildTime = CurTime()
    end
end

--- Repairs previously registered builder callbacks during reload while preserving native undo order.
function BUILDER:RepairUndoCallbacks()
    for _, stack in pairs(undo.GetTable()) do
        for _, nativeEntry in pairs(stack) do
            if ( istable(nativeEntry) and istable(nativeEntry.marauthBuildEntry) ) then
                nativeEntry.Functions = {
                    {
                        function(undoData)
                            return self:RunUndo(undoData, undoData.marauthBuildEntry)
                        end,
                        {},
                    },
                }
            end
        end
    end
end

--- Moves saved physics anchors between authored entity transforms.
---@param data table
---@param originalPos Vector
---@param originalAng Angle
---@param targetPos Vector
---@param targetAng Angle
function BUILDER:RebasePhysicsData(data, originalPos, originalAng, targetPos, targetAng)
    for _, physics in pairs(data.PhysicsObjects or {}) do
        if ( !isvector(physics.Pos) or !isangle(physics.Angle) ) then
            continue
        end

        local pos, ang = WorldToLocal(physics.Pos, physics.Angle, originalPos, originalAng)
        physics.Pos, physics.Angle = LocalToWorld(pos, ang, targetPos, targetAng)
    end

    data.Pos = targetPos
    data.Angle = targetAng
end

--- Restores an authored entity and preserves unsupported records when creation fails. The saved model is reapplied only when it really differs: `GetModel` returns the casing the path was first precached under, and a redundant `SetModel` resets the collision bounds an entity configured in `Initialize`.
---@param record table
---@param client? Player
---@return Entity|nil
function BUILDER:SpawnRecord(record, client)
    if ( record.kind == "spawn" ) then
        return
    end

    if ( !self:IsLayerEnabled(record.layer) ) then
        return
    end

    record = table.Copy(record)
    record.class = self:GetLegacyClass(record.class)
    local adapter = self:GetAdapter(record)
    if ( adapter and adapter.Sanitize ) then
        adapter.Sanitize(record)
    end

    local data = istable(record.dupe) and table.Copy(record.dupe)
    if ( data ) then
        local originalPos = data.Pos or record.pos
        local originalAng = data.Angle or record.ang
        self:RebasePhysicsData(data, originalPos, originalAng, record.pos, record.ang)
    end

    local entity

    if ( record.kind == "npc" and marauth.npc ) then
        local config = table.Copy(record.config or {})
        config.pos = record.pos
        config.ang = record.ang

        if ( record.defKey or config.defKey ) then
            marauth.npc:Spawn(record.npcID or record.id, record.defKey or config.defKey, record.pos, record.ang, config)
        else
            marauth.npc:Register(record.npcID or record.id, config)
        end

        entity = marauth.npc:SpawnRecord(marauth.npc:Get(record.npcID or record.id))
    elseif ( istable(record.dupe) and !(adapter and adapter.PreSpawn) ) then
        duplicator.SetLocalPos(vector_origin)
        duplicator.SetLocalAng(angle_zero)
        local created = duplicator.Paste(client, { [record.id] = data }, {})
        entity = created and created[record.id]
    else
        entity = ents.Create(record.class or "prop_dynamic")

        if ( IsValid(entity) ) then
            if ( data ) then
                duplicator.DoGeneric(entity, data)
            end

            entity:SetPos(record.pos)
            entity:SetAngles(record.ang or angle_zero)

            if ( isstring(record.model) and record.model != "" ) then
                entity:SetModel(record.model)
            end

            for key, value in pairs(record.keyvalues or {}) do
                entity:SetKeyValue(key, tostring(value))
            end

            if ( record.class == "prop_dynamic" ) then
                entity:SetKeyValue("solid", tostring(SOLID_VPHYSICS))
            end

            entity.lootType = record.lootType
            entity.lootOverrides = record.lootOverrides
            entity.marauthBuilderStorageKey = record.storageKey
            entity.resourceType = record.config and record.config.resourceType

            if ( adapter and adapter.PreSpawn ) then
                adapter.PreSpawn(entity, record)
            end

            entity:Spawn()
            entity:Activate()

            if ( data ) then
                duplicator.SetLocalPos(vector_origin)
                duplicator.SetLocalAng(angle_zero)

                if ( !adapter or !adapter.bPreservePhysics ) then
                    duplicator.DoGenericPhysics(entity, client, data)
                end

                entity.EntityMods = data.EntityMods
                entity.BoneMods = data.BoneMods
                entity.PhysicsObjects = data.PhysicsObjects
                duplicator.ApplyEntityModifiers(client, entity)
                duplicator.ApplyBoneModifiers(client, entity)
            end
        end
    end

    if ( !IsValid(entity) ) then
        error("Could not restore " .. tostring(record.class) .. " (" .. record.id .. ")")
    end

    local creator = IsValid(client) and client or isstring(record.owner) and record.owner != "shared" and player.GetBySteamID64(record.owner)
    if ( IsValid(creator) ) then
        local kind = self:GetSandboxKind(record)
        local counts = g_SBoxObjects and g_SBoxObjects[creator:UniqueID()] or {}
        if ( !table.HasValue(counts[kind] or {}, entity) ) then
            creator:AddCount(kind, entity)
        end

        creator:AddCleanup(kind, entity)
        entity:SetCreator(creator)
    end

    self:BindEntity(entity, record)
    self:ApplyAppearance(entity, record.appearance or {})

    if ( isstring(record.model) and record.kind != "npc" and string.lower(entity:GetModel() or "") != string.lower(record.model) ) then
        entity:SetModel(record.model)
    end

    if ( entity.RestoreBuildData and record.buildData ) then
        entity:RestoreBuildData(table.Copy(record.buildData))
    end

    hook.Run("MarauthBuilderRestoreEntity", entity, record, client)

    if ( adapter and adapter.Restore ) then
        adapter.Restore(entity, record)
    end

    if ( record.frozen != false ) then
        if ( (!adapter or !adapter.bPreservePhysics) and (entity:GetMoveType() == MOVETYPE_NONE or entity:GetMoveType() == MOVETYPE_PUSH) ) then
            entity:PhysicsInit(SOLID_VPHYSICS)

            if ( IsValid(entity:GetPhysicsObject()) ) then
                entity:SetMoveType(MOVETYPE_VPHYSICS)
            end
        end

        for i = 0, entity:GetPhysicsObjectCount() - 1 do
            local physics = entity:GetPhysicsObjectNum(i)
            if ( IsValid(physics) ) then
                physics:EnableMotion(false)
                physics:Sleep()
            end
        end
    end

    if ( record.lootType or record.class == "marauth_base_lootable" ) then
        entity.lootTypeID = nil
        marauth.lootable:SetupEntity(entity)
    end

    return entity
end

--- Associates a live entity with stable saved identity and ownership metadata. The identity rides NW2 rather than SyncVars: a cleanup respawns every placement in one tick, and three reliable broadcasts per placement overflow every client's reliable buffer.
---@param entity Entity
---@param record table
function BUILDER:BindEntity(entity, record)
    self.entities[record.id] = entity
    entity.marauthBuilderID = record.id
    entity.marauthBuilderStorageKey = record.storageKey
    entity.lootType = record.lootType
    entity.lootOverrides = record.lootOverrides
    entity:SetNW2String("builder.id", tostring(record.id))
    entity:SetNW2String("builder.owner", tostring(record.owner or "shared"))
    entity:SetNW2String("builder.layer", tostring(record.layer or "base"))
end

--- Refreshes authored loot settings in place while retaining persistent contents and gameplay locks.
---@param entity Entity
---@param record table
function BUILDER:RefreshAuthoredLootable(entity, record)
    if ( !IsValid(entity) or !marauth.lootable or (!record.lootType and record.class != "marauth_base_lootable") ) then
        return
    end

    entity.lootTypeID = nil
    entity.lootTypeDerived = nil
    entity.lootTypeDerivedFrom = nil
    marauth.lootable:SetupEntity(entity)
end

--- Applies a rigid authored transform to all native physics bones together.
---@param entity Entity
---@param position Vector
---@param angles Angle
function BUILDER:MoveEntity(entity, position, angles)
    local origin = entity:GetPos()
    local orientation = entity:GetAngles()
    local bones = {}

    for index = 0, entity:GetPhysicsObjectCount() - 1 do
        local physics = entity:GetPhysicsObjectNum(index)
        if ( !IsValid(physics) ) then
            continue
        end

        local pos, ang = WorldToLocal(physics:GetPos(), physics:GetAngles(), origin, orientation)
        bones[#bones + 1] = { object = physics, pos = pos, ang = ang }
    end

    entity:SetPos(position)
    entity:SetAngles(angles)

    for _, bone in ipairs(bones) do
        local pos, ang = LocalToWorld(bone.pos, bone.ang, position, angles)
        bone.object:SetPos(pos)
        bone.object:SetAngles(ang)
        bone.object:Wake()
    end

    local adapter = self:GetAdapter({ class = entity:GetClass() })
    if ( adapter and isfunction(adapter.OnTransform) ) then
        adapter.OnTransform(entity, position, angles)
    end
end

--- Returns whether authored entity settings changed independently of labels and grouping.
---@param previous? table
---@param record table
---@return boolean
function BUILDER:HasPlacementChanges(previous, record)
    if ( !previous ) then
        return true
    end

    for _, key in ipairs({ "class", "model", "pos", "ang", "appearance", "dupe", "config", "buildData", "keyvalues", "parent", "frozen", "resourceType", "lootType", "lootOverrides", "storageKey" }) do
        if ( !self:ValuesEqual(previous[key], record[key]) ) then
            return true
        end
    end

    return false
end

--- Updates the NPC registry's authored anchor without moving its live gameplay entity.
---@param record table
function BUILDER:UpdateNPCAnchor(record)
    if ( record.kind != "npc" or !marauth.npc ) then
        return
    end

    local npc = marauth.npc:Get(record.npcID)
    if ( npc ) then
        npc.pos = record.pos
        npc.ang = record.ang
    end
end

--- Applies an authored freeze state to every physics body of a live entity.
---@param entity Entity
---@param bFrozen boolean
function BUILDER:SetEntityFrozen(entity, bFrozen)
    for i = 0, entity:GetPhysicsObjectCount() - 1 do
        local physics = entity:GetPhysicsObjectNum(i)
        if ( IsValid(physics) ) then
            physics:EnableMotion(!bFrozen)
        end
    end
end

--- Captures transient gameplay state for a live authored replacement without serializing it.
---@param entity Entity
---@param record table
---@return table|nil
function BUILDER:CaptureLiveGameplay(entity, record)
    local adapter = self:GetAdapter(record)
    if ( !adapter or !adapter.CaptureGameplay ) then
        return
    end

    local bCaptured, gameplay = pcall(adapter.CaptureGameplay, entity, record)
    if ( !bCaptured ) then
        marauth.util:PrintWarning("[Build Mode] Could not retain live object state: " .. tostring(gameplay))
        return
    end

    return gameplay
end

--- Restores transient gameplay state after an authored replacement without serializing it.
---@param entity Entity
---@param record table
---@param gameplay? table
---@return boolean
---@return string|nil
function BUILDER:RestoreLiveGameplay(entity, record, gameplay)
    local adapter = self:GetAdapter(record)
    if ( !gameplay or !IsValid(entity) or !adapter or !adapter.RestoreGameplay ) then
        return true
    end

    local bRestored, reason = pcall(adapter.RestoreGameplay, entity, gameplay, record)

    return bRestored, !bRestored and tostring(reason) or nil
end

--- Returns the placement ids an edit can have changed on the map: the patch's own placements, or every placement when it toggles a layer, which shows or hides records the patch does not name.
---@param previous table
---@param patch? table
---@return table<string, boolean>
function BUILDER:GetPatchedPlacements(previous, patch)
    local keys = {}

    if ( patch ) then
        local bLayerChanged = false

        for _, change in ipairs(patch) do
            if ( change.collection == "layers" ) then
                bLayerChanged = true
                break
            end

            if ( change.collection == "placements" ) then
                keys[change.id] = true
            end
        end

        if ( !bLayerChanged ) then
            return keys
        end
    end

    for id in pairs(previous.placements) do
        keys[id] = true
    end

    for id in pairs(self.layout.placements) do
        keys[id] = true
    end

    return keys
end

--- Applies authored changes independently of gameplay motion and destruction. With the edit's patch, only the placements it names are visited: an unchanged placement on an unchanged layer needs no work, and comparing all of them made every edit walk the whole layout a second time.
---@param previous table
---@param patch? table
function BUILDER:ApplyChanges(previous, patch)
    self.bRestoring = true
    self.restoreErrors = self.restoreErrors or {}
    self.retiredEntities = self.retiredEntities or {}
    local changedEntities = {}

    for id in pairs(self:GetPatchedPlacements(previous, patch)) do
        local record = self.layout.placements[id]
        local entity = self.entities[id]
        local old = previous.placements[id]

        if ( !record or !self:IsLayerEnabled(record.layer) ) then
            if ( IsValid(entity) ) then
                entity:Remove()
                changedEntities[id] = true
            end

            if ( entity != nil ) then
                self.retiredEntities[id] = entity
            end

            self.entities[id] = nil
        elseif ( record.kind != "spawn" ) then
            if ( !IsValid(entity) ) then
                local oldLayer = old and previous.layers[old.layer or "base"]
                if ( old and oldLayer and oldLayer.enabled and !self:HasPlacementChanges(old, record) ) then
                    continue
                end

                local retired = entity or self.retiredEntities[id]
                local bSuccess, reason = pcall(self.SpawnRecord, self, record, self.actionClient)
                self.restoreErrors[id] = !bSuccess and tostring(reason) or nil

                if ( bSuccess and IsValid(self.entities[id]) ) then
                    self:RetargetNativeUndo(retired, self.entities[id])
                    self.retiredEntities[id] = nil
                elseif ( !bSuccess ) then
                    marauth.util:PrintWarning("[Build Mode] " .. tostring(reason))
                end

                changedEntities[id] = true
            elseif ( !self:ValuesEqual(old, record) ) then
                local bTransformChanged = !old or !self:ValuesEqual(old.pos, record.pos) or !self:ValuesEqual(old.ang, record.ang)
                local bPoseChanged = old and istable(old.dupe) and istable(record.dupe) and !self:ValuesEqual(self:GetAuthoredPhysics(old), self:GetAuthoredPhysics(record))
                if ( (bTransformChanged or bPoseChanged) and !(self.liveCaptured and self.liveCaptured[id]) ) then
                    self:MoveEntity(entity, record.pos, record.ang or angle_zero)
                    self:ApplyPhysicsPose(entity, record)
                end

                if ( !old or !self:ValuesEqual(old.appearance, record.appearance) ) then
                    self:ApplyAppearance(entity, record.appearance or {})
                end

                self:BindEntity(entity, record)

                if ( !old or !self:ValuesEqual(old.lootType, record.lootType) or !self:ValuesEqual(old.lootOverrides, record.lootOverrides) ) then
                    self:RefreshAuthoredLootable(entity, record)
                end

                local bStateChanged = old and (self:HasDupeStateChanged(old, record) or !self:ValuesEqual(old.config, record.config) or !self:ValuesEqual(old.buildData, record.buildData))

                if ( bStateChanged and !(self.liveCaptured and self.liveCaptured[id]) ) then
                    local gameplay = self:CaptureLiveGameplay(entity, old)
                    entity:Remove()
                    self.entities[id] = nil
                    local bSuccess, reason = pcall(self.SpawnRecord, self, record)
                    if ( bSuccess ) then
                        self:RetargetNativeUndo(entity, self.entities[id])
                        bSuccess, reason = self:RestoreLiveGameplay(reason, record, gameplay)
                    end

                    self.restoreErrors[id] = !bSuccess and tostring(reason) or nil

                    if ( !bSuccess ) then
                        marauth.util:PrintWarning("[Build Mode] " .. tostring(reason))
                    end

                    changedEntities[id] = true
                elseif ( record.frozen != nil and (!old or old.frozen != record.frozen) and !(self.liveCaptured and self.liveCaptured[id]) ) then
                    self:SetEntityFrozen(entity, record.frozen)
                end

                self:UpdateNPCAnchor(record)
            end
        end
    end

    self:RestoreConstraints(previous, changedEntities)

    self.bRestoring = false
end

--- Rebuilds saved physical relationships after their endpoints are available.
function BUILDER:RestoreConstraints(previous, changedEntities)
    self.restoreErrors = self.restoreErrors or {}
    local captured = {}
    for _, entity in pairs(self.capturedConstraints or {}) do
        if ( IsValid(entity) ) then
            captured[entity] = true
        end
    end

    for id, entity in pairs(self.constraints) do
        local spec = self.layout.constraints[id]
        local bChanged = !spec or previous and !self:ValuesEqual(previous.constraints[id], spec)

        for _, endpoint in pairs(spec and spec.Entity or {}) do
            if ( changedEntities and changedEntities[endpoint.Index] ) then
                bChanged = true
            end
        end

        if ( bChanged ) then
            if ( IsValid(entity) and !captured[entity] ) then
                entity:Remove()
            end

            self.constraints[id] = nil
        end
    end

    for id, entity in pairs(self.capturedConstraints or {}) do
        if ( self.layout.constraints[id] and IsValid(entity) ) then
            self.constraints[id] = entity
        end
    end

    for id, record in pairs(self.layout.placements) do
        local entity = self.entities[id]
        local parent = self.entities[record.parent]
        local old = previous and previous.placements[id]
        if ( IsValid(entity) and (!previous or changedEntities[id] or !old or old.parent != record.parent) ) then
            if ( hook.Run("MarauthBuilderShouldRestoreParent", entity, record, parent) != false ) then
                entity:SetParent(IsValid(parent) and parent or NULL)
            end
        end
    end

    for id, spec in pairs(self.layout.constraints or {}) do
        if ( IsValid(self.constraints[id]) ) then
            continue
        end

        local bChanged = !previous or !self:ValuesEqual(previous.constraints[id], spec)
        for _, endpoint in pairs(spec.Entity or {}) do
            if ( changedEntities and changedEntities[endpoint.Index] ) then
                bChanged = true
            end
        end

        if ( !bChanged ) then
            continue
        end

        local bAvailable = true
        local lookup = {}

        for _, endpoint in pairs(spec.Entity or {}) do
            if ( !endpoint.World ) then
                lookup[endpoint.Index] = self.entities[endpoint.Index]

                if ( !IsValid(lookup[endpoint.Index]) ) then
                    bAvailable = false
                end
            end
        end

        if ( bAvailable ) then
            local bSuccess, entity = pcall(duplicator.CreateConstraintFromTable, table.Copy(spec), lookup, self.actionClient)
            if ( bSuccess and IsValid(entity) ) then
                self.constraints[id] = entity
                self.restoreErrors[id] = nil
            else
                self.restoreErrors[id] = marauth.language:Pack("builder.server.constraint_restore_failed", tostring(spec.Type))
                marauth.util:PrintWarning("[Build Mode] Could not restore constraint " .. tostring(spec.Type))
            end
        end
    end
end

--- Rebuilds the live map from the baseline, never copying gameplay changes back.
function BUILDER:Restore()
    if ( !self.layout ) then
        return
    end

    self.bRestoring = true

    for _, entity in pairs(self.constraints) do
        if ( IsValid(entity) ) then
            entity:Remove()
        end
    end

    for _, entity in pairs(self.entities) do
        if ( IsValid(entity) ) then
            entity:Remove()
        end
    end

    self.entities = {}
    self.constraints = {}
    self.restoreErrors = {}

    for _, record in SortedPairs(self.layout.placements) do
        local bSuccess, reason = pcall(self.SpawnRecord, self, record)

        if ( !bSuccess ) then
            self.restoreErrors[record.id] = tostring(reason)
            marauth.util:PrintWarning("[Build Mode] " .. tostring(reason))
        end
    end

    self:RestoreConstraints()

    self.bRestoring = false
    self:RefreshDerived()

    if ( self.SyncAll ) then
        self:SyncAll()
    end
end

--- Repairs retained authoring services while preserving live entity identities and gameplay physics. The layout survives a Lua refresh, so acknowledged client mirrors stay valid and are not resent; only a mirror whose transfer the refresh interrupts is marked incomplete, and it is rebuilt when its client asks again. The edit tokens survive with the layout for the same reason: those mirrors hold them, and a fresh set would reject every edit a mirror sends until its record changed.
function BUILDER:ReloadLiveLayout()
    self:RepairUndoCallbacks()
    timer.Remove("marauth.builder.checkpoint:" .. self:GetSessionPath())
    self.lastCheckpointTime = self.lastCheckpointTime or os.time()

    for client in pairs(self.syncTransfers) do
        self.syncedClients[client] = nil
    end

    self.syncTransfers = {}

    if ( !self.layout ) then
        self:Load()
        return
    end

    self:RefreshDerived()

    if ( self.RetireLegacyRuntime ) then
        self:RetireLegacyRuntime()
    end
end

--- Records the layout already on disk as the verified checkpoint: the bookkeeping a successful `Save` does, for a load that found nothing to write.
function BUILDER:MarkCheckpointed()
    timer.Remove("marauth.builder.checkpoint:" .. self:GetSessionPath())
    self.saveStatus = "@builder.server.save.saved"
    self.checkpointRevision = self.layout.revision or 0
    self.savedRevision = self.checkpointRevision
    self.lastCheckpointTime = os.time()
end

--- Loads and migrates a layout without overwriting malformed or future-version data. A layout read from the session file that no journal edit, legacy import or history archive touched is exactly what is on disk already, so it is not written back: rewriting and re-verifying a layout that size took about a second and a half of every boot.
function BUILDER:Load()
    if ( self.InvalidateEditorTokens ) then
        self:InvalidateEditorTokens()
    end

    local path = self:GetSessionPath()
    local decoded = marauth.util:ReadJSON(path, true)
    local bFromSessionFile = decoded != nil and file.Exists(path, "DATA")

    if ( !file.Exists(path, "DATA") and file.Exists(path .. ".previous.json", "DATA") ) then
        decoded = marauth.util:ReadJSON(path .. ".previous.json", true)
    end

    local layout = decoded and self:DecodeValue(decoded)

    if ( (file.Exists(path, "DATA") or decoded) and !self:ValidateLayout(layout) ) then
        self.readOnly = true
        self.layout = self:EmptyLayout()
        self.saveStatus = "@builder.server.save.layout_unavailable"
        marauth.util:PrintWarning("[Build Mode] Invalid or incompatible layout; original file preserved.")
        return
    end

    self.layout = layout or self:EmptyLayout()
    self.layout.constraints = self.layout.constraints or {}
    self.layout.imports = self.layout.imports or {}
    self.layout.history = self.layout.history or {}
    self.layout.environment = self.layout.environment or {}
    self.readOnly = false

    local loadedRevision = self.layout.revision or 0
    local loadedImports = table.Count(self.layout.imports)

    local recovered, recoveryError = self:RecoverJournal(self.layout)
    if ( !recovered ) then
        self.readOnly = true
        self.saveStatus = "@builder.server.save.layout_unavailable"
        marauth.util:PrintWarning("[Build Mode] " .. tostring(recoveryError))
        return
    end

    self.layout = recovered
    local bImported, reason = true, nil

    if ( self.ImportLegacy ) then
        bImported, reason = self:ImportLegacy()
    end

    local bArchived = bImported != false and self:ArchiveHistory()
    local bUnchanged = !bArchived and bFromSessionFile and ( self.layout.revision or 0 ) == loadedRevision and table.Count(self.layout.imports) == loadedImports

    if ( bImported == false or ( !bUnchanged and !self:Save() ) ) then
        self.readOnly = true
        self.saveStatus = "@builder.server.save.migration_needs_attention"
        marauth.util:PrintWarning("[Build Mode] " .. tostring(reason or "Could not persist imported layout."))
        return
    end

    if ( bUnchanged ) then
        self:MarkCheckpointed()
    end

    self:Restore()

    if ( self.RetireLegacyRuntime ) then
        self:RetireLegacyRuntime()
    end
end
