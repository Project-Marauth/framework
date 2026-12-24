local BUILDER = marauth.builder

--- Returns a validated selection without applying partial operations.
---@param client Player
---@param ids table
---@return table|nil
---@return string|nil
function BUILDER:ValidateSelection(client, ids)
    if ( !istable(ids) or #ids < 1 or #ids > MARAUTH_BUILDER_SELECTION_LIMIT ) then
        return nil, marauth.language:Pack("builder.server.select_limit", MARAUTH_BUILDER_SELECTION_LIMIT)
    end

    local records = {}
    local seen = {}

    for i = 1, #ids do
        local record = self.layout.placements[ids[i]]
        if ( !record or seen[ids[i]] ) then
            return nil, "@builder.server.selection_changed"
        end

        local bAllowed, reason = self:CanEditRecord(client, record)
        if ( !bAllowed ) then
            return nil, reason
        end

        seen[ids[i]] = true
        records[#records + 1] = record
    end

    return records
end

--- Collects constraints between authored endpoints, omitting transient external entities.
---@param layout table
---@param entities table
function BUILDER:CaptureConstraints(layout, entities)
    local touched = {}
    local targets = {}

    for _, entity in pairs(entities) do
        if ( IsValid(entity) and entity.marauthBuilderID ) then
            touched[entity.marauthBuilderID] = true
            targets[#targets + 1] = entity
        end
    end

    if ( #targets == 0 ) then
        return true
    end

    local bSuccess, copy = pcall(duplicator.CopyEnts, targets)
    if ( !bSuccess or !istable(copy) or !istable(copy.Constraints) ) then
        return false, "@builder.server.constraints_serialize_failed"
    end

    for id, spec in pairs(layout.constraints) do
        for _, endpoint in pairs(spec.Entity or {}) do
            if ( touched[endpoint.Index] ) then
                layout.constraints[id] = nil
                break
            end
        end
    end

    for _, spec in pairs(copy.Constraints or {}) do
        local data = self:DecodeValue(self:EncodeValue(spec))
        local bSupported = true

        for _, endpoint in pairs(data.Entity or {}) do
            if ( !endpoint.World ) then
                local entity = Entity(tonumber(endpoint.Index) or -1)
                local id = IsValid(entity) and entity.marauthBuilderID

                if ( !id or !layout.placements[id] ) then
                    bSupported = false
                    break
                end

                endpoint.Index = id
            end
        end

        if ( bSupported ) then
            local encoded = util.TableToJSON(self:EncodeValue(data))
            local id = "constraint." .. util.CRC(encoded)
            layout.constraints[id] = data
            self.capturedConstraints = self.capturedConstraints or {}
            self.capturedConstraints[id] = spec.Constraint
        end
    end

    return true
end

--- Captures a player's newly spawned entity without adopting unrelated temporary objects.
---@param client Player
---@param entity Entity
---@return boolean
---@return string|nil
function BUILDER:Adopt(client, entity)
    if ( !self:IsBuilding(client) ) then
        return false, "@builder.server.enter_build"
    end

    if ( IsValid(entity) and self.layout.placements[entity.marauthBuilderID] ) then
        return false, "@builder.server.already_permanent"
    end

    local bAllowed, reason = self:CanManipulate(client, entity)
    if ( !bAllowed ) then
        return false, reason
    end

    local record, errorMessage = self:Capture(entity)
    if ( !record ) then
        return false, errorMessage
    end

    record.owner = client:SteamID64()
    record.creatorName = client:Nick()
    record.layer = self:GetState(client).layer
    if ( !self:IsLayerEnabled(record.layer) ) then
        return false, "@builder.server.enable_event_layer_place"
    end

    self.entities[record.id] = entity

    local bSuccess, failure = self:Commit(client, "Place " .. record.name, function(layout)
        layout.placements[record.id] = record
    end)

    if ( bSuccess ) then
        self:BindEntity(entity, record)
    else
        self.entities[record.id] = nil
    end

    return bSuccess, failure
end

--- Stores a completed deliberate edit rather than periodically sampling the world.
---@param client Player
---@param entities table
---@param label string
---@return boolean
---@return string|nil
function BUILDER:CaptureEdit(client, entities, label, bPreserveAnchors)
    if ( self.bRestoring or !self:IsBuilding(client) ) then
        return false
    end

    self.liveCaptured = {}
    for _, entity in pairs(entities) do
        if ( IsValid(entity) and entity.marauthBuilderID ) then
            self.liveCaptured[entity.marauthBuilderID] = true
        end
    end

    local bSuccess, reason = self:Commit(client, label, function(layout)
        for _, entity in pairs(entities) do
            local id = entity.marauthBuilderID
            local previous = layout.placements[id]

            if ( previous and IsValid(entity) ) then
                local record, reason = self:Capture(entity, previous)
                if ( !record ) then
                    return false, reason
                end

                if ( bPreserveAnchors and (record.kind == "npc" or string.StartWith(record.class, "npc_")) ) then
                    if ( record.dupe ) then
                        self:RebasePhysicsData(record.dupe, record.pos, record.ang, previous.pos, previous.ang)
                    end

                    record.pos = previous.pos
                    record.ang = previous.ang
                end

                layout.placements[id] = record
            end
        end

        return self:CaptureConstraints(layout, entities)
    end)

    self.liveCaptured = nil
    self.capturedConstraints = nil

    return bSuccess, reason
end

--- Returns current world-weapon metadata without trusting saved permission fields.
---@param record table
---@return table|nil
function BUILDER:GetWeaponDefinition(record)
    return weapons.GetStored(record.class or "") or list.GetEntry("Weapon", record.class or "")
end

--- Classifies restored objects using the same count categories as Sandbox factories.
---@param record table
---@return string
function BUILDER:GetSandboxKind(record)
    local class = record.class or ""

    if ( record.kind == "weapon" or self:GetWeaponDefinition(record) ) then
        return "sents"
    end

    if ( string.StartWith(class, "prop_vehicle") or record.dupe and record.dupe.VehicleTable ) then
        return "vehicles"
    end

    if ( class == "prop_ragdoll" ) then
        return "ragdolls"
    end

    if ( class == "prop_effect" ) then
        return "effects"
    end

    if ( string.StartWith(class, "npc_") or record.kind == "npc" ) then
        return "npcs"
    end

    if ( class == "prop_physics" or class == "prop_dynamic" or class == "prop_dynamic_override" ) then
        return "props"
    end

    return "sents"
end

--- Validates the original Sandbox spawn permissions and limits for a recreated object.
---@param client Player
---@param record table
---@return boolean
---@return string|nil
function BUILDER:CanSpawnRecord(client, record)
    local class = record.class or ""

    if ( record.kind == "spawn" ) then
        return client:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) and self:IsFiniteTransform(record.pos) and self:IsFiniteTransform(record.ang), "@builder.server.restricted.spawn"
    end

    local event = "PlayerSpawnSENT"
    local argument = class
    local weapon = self:GetWeaponDefinition(record)
    local bWeapon = record.kind == "weapon" or weapon != nil

    if ( bWeapon ) then
        if ( !weapon ) then
            return false, marauth.language:Pack("builder.server.weapon_unavailable", class)
        end

        if ( !client:HasPrivilege(MARAUTH_PRIV_SPAWN_SWEP) ) then
            return false, "@builder.server.spawn_weapons_restricted"
        end

        if ( !client:IsAdmin() and (!weapon.Spawnable or weapon.AdminOnly or weapon.WorldModel == "") ) then
            return false, "@builder.server.weapon_admin_only"
        end

        event = "PlayerSpawnSWEP"
    elseif ( string.StartWith(class, "prop_vehicle") or record.dupe and record.dupe.VehicleTable ) then
        event = "PlayerSpawnVehicle"
        argument = record.model
    elseif ( class == "prop_ragdoll" ) then
        event = "PlayerSpawnRagdoll"
        argument = record.model
    elseif ( class == "prop_effect" ) then
        event = "PlayerSpawnEffect"
        argument = record.model
    elseif ( class == "prop_physics" or class == "prop_dynamic" or class == "prop_dynamic_override" ) then
        event = "PlayerSpawnProp"
        argument = record.model
    elseif ( string.StartWith(class, "npc_") or record.kind == "npc" ) then
        event = "PlayerSpawnNPC"
    end

    if ( hook.Run(event, client, argument, bWeapon and weapon or nil) == false ) then
        return false, marauth.language:Pack("builder.server.spawn_prevented", class)
    end

    local stored = scripted_ents.GetStored(class)
    if ( stored and stored.t and stored.t.AdminOnly and !client:IsAdmin() ) then
        return false, "@builder.server.entity_admin_only"
    end

    if ( !self:IsFiniteTransform(record.pos) or !self:IsFiniteTransform(record.ang) ) then
        return false, "@builder.server.placement_transform_invalid"
    end

    return true
end

--- Applies aggregate Sandbox limits before committing a prefab or duplicate batch.
---@param client Player
---@param records table
---@return boolean
---@return string|nil
function BUILDER:CanSpawnBatch(client, records, relationships)
    local counts = {}

    for _, record in ipairs(records) do
        if ( record.kind == "spawn" ) then
            continue
        end

        local kind = self:GetSandboxKind(record)
        counts[kind] = (counts[kind] or 0) + 1
    end

    local group = client:GetUsergroupData()

    if ( table.Count(relationships or {}) > 0 ) then
        if ( !client:HasPrivilege(MARAUTH_PRIV_TOOLGUN) ) then
            return false, "@builder.server.requires_toolgun_privilege"
        end

        counts.constraints = table.Count(relationships)
        counts.ropeconstraints = 0
        for _, spec in pairs(relationships) do
            if ( !duplicator.ConstraintType[spec.Type] ) then
                return false, marauth.language:Pack("builder.server.constraint_unavailable", tostring(spec.Type))
            end

            if ( spec.Type == "Rope" or spec.Type == "Elastic" or spec.Type == "Hydraulic" or spec.Type == "Pulley" or spec.Type == "Winch" ) then
                counts.ropeconstraints = counts.ropeconstraints + 1
            end
        end
    end

    for kind, count in pairs(counts) do
        local limit = group and group:GetLimit(kind)
        local convar = GetConVar("sbox_max" .. kind)
        if ( limit == nil and convar ) then
            limit = convar:GetInt()
        end

        if ( limit and limit >= 0 and client:GetCount(kind) + count > limit ) then
            return false, marauth.language:Pack("builder.server.exceed_limit", kind)
        end
    end

    return true
end

--- Removes all selected objects and their saved physical relationships together.
---@param client Player
---@param ids table
---@return boolean
---@return string|nil
function BUILDER:DeleteSelection(client, ids)
    local records, reason = self:ValidateSelection(client, ids)
    if ( !records ) then
        return false, reason
    end

    return self:Commit(client, "Remove objects", function(layout)
        local removed = {}

        for _, record in ipairs(records) do
            removed[record.id] = true
            layout.placements[record.id] = nil
        end

        for id, spec in pairs(layout.constraints) do
            for _, endpoint in pairs(spec.Entity or {}) do
                if ( removed[endpoint.Index] ) then
                    layout.constraints[id] = nil
                    break
                end
            end
        end
    end)
end

--- Computes alignment, grid snapping or a rigid group transform.
---@param records table
---@param data table
---@return table|nil
---@return string|nil
function BUILDER:TransformRecords(records, data)
    local reference = self.layout.placements[data.reference or records[1].id]
    if ( !reference ) then
        return nil, "@builder.server.select_alignment_reference"
    end

    local targetPos = data.pos or reference.pos
    local targetAng = data.ang or reference.ang or angle_zero
    if ( !self:IsFiniteTransform(targetPos) or !self:IsFiniteTransform(targetAng) ) then
        return nil, "@builder.server.invalid_transform"
    end

    local transformed = {}

    for _, source in ipairs(records) do
        local record = table.Copy(source)

        if ( data.preset == "snap" ) then
            local grid = math.Clamp(tonumber(data.grid) or 16, 1, 1024)
            record.pos = Vector(math.Round(record.pos.x / grid) * grid, math.Round(record.pos.y / grid) * grid, math.Round(record.pos.z / grid) * grid)
        elseif ( data.preset == "align_x" ) then
            record.pos.x = reference.pos.x
        elseif ( data.preset == "align_y" ) then
            record.pos.y = reference.pos.y
        elseif ( data.preset == "align_z" ) then
            record.pos.z = reference.pos.z
        elseif ( data.preset == "align_angles" ) then
            record.ang = reference.ang
        else
            local pos, ang = WorldToLocal(source.pos, source.ang or angle_zero, reference.pos, reference.ang or angle_zero)
            record.pos, record.ang = LocalToWorld(pos, ang, targetPos, targetAng)
        end

        transformed[#transformed + 1] = record
    end

    return transformed
end

--- Copies a selection or prefab with new owner identities and internal relationships.
---@param client Player
---@param records table
---@param constraints table
---@param position Vector
---@param angles Angle
---@param origin Vector
---@param orientation Angle
---@return boolean
---@return string|nil
---@return table created References to the copies.
function BUILDER:PlaceCopies(client, records, constraints, position, angles, origin, orientation)
    if ( #records < 1 or #records > MARAUTH_BUILDER_SELECTION_LIMIT ) then
        return false, "@builder.server.prefab_exceeds_selection"
    end

    if ( !self:IsFiniteTransform(position) or !self:IsFiniteTransform(angles) ) then
        return false, "@builder.server.invalid_placement_transform"
    end

    if ( !self:IsLayerEnabled(self:GetState(client).layer) ) then
        return false, "@builder.server.enable_layer_place"
    end

    local replacements = {}
    local copies = {}
    local created = {}
    local copiedGroups = {}

    for _, source in ipairs(records) do
        local record = table.Copy(source)
        local localPos, localAng = WorldToLocal(source.pos, source.ang or angle_zero, origin, orientation)
        record.pos, record.ang = LocalToWorld(localPos, localAng, position, angles)
        record.id = self:NewID()
        replacements[source.id] = record.id
        record.owner = client:SteamID64()
        record.creatorName = client:Nick()
        record.layer = self:GetState(client).layer

        if ( source.group and self.layout.groups[source.group] ) then
            if ( !copiedGroups[source.group] ) then
                local group = table.Copy(self.layout.groups[source.group])
                group.id = self:NewID()
                group.name = group.name .. " copy"
                group.owner = client:SteamID64()
                copiedGroups[source.group] = group
            end

            record.group = copiedGroups[source.group].id
        else
            record.group = nil
        end

        record.storageKey = nil

        if ( record.kind == "npc" ) then
            record.npcID = "build." .. record.id
        end

        local bAllowed, reason = self:CanSpawnRecord(client, record)
        if ( !bAllowed ) then
            return false, reason
        end

        copies[#copies + 1] = record
        created[#created + 1] = { collection = "placements", id = record.id }
    end

    for _, record in ipairs(copies) do
        record.parent = replacements[record.parent]
    end

    local copiedConstraints = {}
    for _, source in pairs(constraints or {}) do
        local spec = table.Copy(source)
        local bInternal = true

        for _, endpoint in pairs(spec.Entity or {}) do
            if ( endpoint.World or !replacements[endpoint.Index] ) then
                bInternal = false
                break
            end

            endpoint.Index = replacements[endpoint.Index]

            if ( isvector(endpoint.WPos) ) then
                local point = WorldToLocal(endpoint.WPos, angle_zero, origin, orientation)
                endpoint.WPos = LocalToWorld(point, angle_zero, position, angles)
            end
        end

        if ( bInternal ) then
            copiedConstraints[self:NewID()] = spec
        end
    end

    local bWithinLimits, limitReason = self:CanSpawnBatch(client, copies, copiedConstraints)
    if ( !bWithinLimits ) then
        return false, limitReason
    end

    local bCommitted, reason = self:Commit(client, "Duplicate objects", function(layout)
        for _, record in ipairs(copies) do
            layout.placements[record.id] = record
        end

        for _, group in pairs(copiedGroups) do
            layout.groups[group.id] = group
        end

        for id, spec in pairs(copiedConstraints) do
            layout.constraints[id] = spec
        end
    end)

    return bCommitted, reason, created
end

--- Rejects layer-wide edits if any owned placement or zone is protected.
---@param client Player
---@param layerID string
---@return boolean
---@return string|nil
function BUILDER:CanEditLayer(client, layerID)
    for _, collection in ipairs({ self.layout.placements, self.layout.zones }) do
        for _, record in pairs(collection) do
            if ( (record.layer or "base") == layerID ) then
                local bAllowed, reason = self:CanEditRecord(client, record)
                if ( !bAllowed ) then
                    return false, reason
                end

                bAllowed, reason = self:CanManipulate(client, self.entities[record.id])
                if ( !bAllowed ) then
                    return false, reason
                end
            end
        end
    end

    return true
end

--- Checks a group and everything in it, because its name is shared by all of them and Safety Mode covers each one.
---@param client Player
---@param groupID string
---@return boolean
---@return string|nil
function BUILDER:CanEditGroup(client, groupID)
    for _, collection in ipairs({ self.layout.placements, self.layout.zones }) do
        for _, record in pairs(collection) do
            if ( record.group == groupID ) then
                local bAllowed, reason = self:CanEditRecord(client, record)
                if ( !bAllowed ) then
                    return false, reason
                end
            end
        end
    end

    return self:CanEditRecord(client, self.layout.groups[groupID])
end

--- Returns a bounded, trimmed user-facing label.
---@param value any
---@return string|nil
function BUILDER:ValidateName(value)
    if ( !isstring(value) ) then
        return
    end

    value = string.Trim(value)
    if ( value == "" or #value > 96 ) then
        return
    end

    return value
end

--- Executes a server-authoritative editing request.
---@param client Player
---@param action string
---@param data table
---@return boolean
---@return string|nil
function BUILDER:RunAction(client, action, data)
    if ( action == "request" ) then
        self:RequestSync(client, data.revision, data.force == true)
        return true
    end

    local state = self:GetState(client)

    if ( action == "mode" or action == "safety" ) then
        local bProtected = state.enabled == true and state.safety == true

        if ( !isbool(data.enabled) ) then
            return false, "@builder.server.invalid_mode_toggle"
        end

        if ( action == "mode" ) then
            state.enabled = data.enabled
            if ( !state.enabled ) then
                state.safety = false
            end
        else
            if ( !self:IsBuilding(client) ) then
                return false, "@builder.server.enter_build"
            end

            state.safety = data.enabled
        end

        self:SyncState(client)

        if ( bProtected != (state.enabled == true and state.safety == true) ) then
            self:SyncProtection(client:SteamID64())
        end

        return true
    end

    if ( !self:IsBuilding(client) ) then
        return false, "@builder.server.enter_build"
    end

    if ( action == "spawn_create" ) then
        if ( !client:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS) ) then
            return false, "@builder.server.restricted.spawn"
        end

        if ( data.roleKind != "faction" and data.roleKind != "class" ) then
            return false, "@builder.server.invalid_role_kind"
        end

        local registry = data.roleKind == "faction" and marauth.faction or marauth.class
        local role = registry:Get(data.roleID)
        local name = self:ValidateName(data.name or "Spawn point")
        if ( !role or !name or !self:IsFiniteTransform(data.pos) or !self:IsFiniteTransform(data.ang) ) then
            return false, "@builder.server.invalid_spawn_point"
        end

        if ( !self:IsLayerEnabled(state.layer) ) then
            return false, "@builder.server.enable_active_layer"
        end

        local id = self:NewID()

        return self:Commit(client, "Create spawn point", function(layout)
            layout.placements[id] = {
                id = id,
                kind = "spawn",
                class = "marauth_spawn_marker",
                name = name,
                pos = data.pos,
                ang = data.ang,
                owner = client:SteamID64(),
                creatorName = client:Nick(),
                layer = state.layer,
                config = { roleKind = data.roleKind, roleID = role.id or role.uniqueID, label = name },
            }
        end)
    end

    if ( action == "layer_select" ) then
        if ( !self:GetLayer(data.id) ) then
            return false, "@builder.server.unknown_layer"
        end

        state.layer = data.id
        self:SyncState(client)
        return true
    end

    if ( action == "adopt" ) then
        if ( !client:HasPrivilege(MARAUTH_PRIV_PROPERTY) ) then
            return false, "@builder.server.entity_properties_restricted"
        end

        return self:Adopt(client, Entity(tonumber(data.entity) or -1))
    end

    if ( action == "delete" ) then
        return self:DeleteSelection(client, data.ids)
    end

    if ( action == "layer_create" ) then
        local name = self:ValidateName(data.name)
        if ( !name ) then
            return false, "@builder.server.layer_name_length"
        end

        local id = self:NewID()

        return self:Commit(client, "Create layer " .. name, function(layout)
            layout.layers[id] = { id = id, name = name, enabled = true, owner = client:SteamID64() }
        end)
    end

    if ( action == "layer_toggle" ) then
        if ( data.id == "base" ) then
            return false, "@builder.server.base_layer_enabled"
        end

        if ( !self:GetLayer(data.id) or !isbool(data.enabled) ) then
            return false, "@builder.server.invalid_layer"
        end

        local bAllowed, reason = self:CanEditLayer(client, data.id)
        if ( !bAllowed ) then
            return false, reason
        end

        return self:Commit(client, "Change event layer", function(layout)
            layout.layers[data.id].enabled = data.enabled
        end)
    end

    if ( action == "group_rename" ) then
        if ( !isstring(data.id) or !self.layout.groups[data.id] ) then
            return false, "@builder.server.group_missing"
        end

        local name = self:ValidateName(data.name)
        if ( !name ) then
            return false, "@builder.server.group_name_length"
        end

        local bAllowed, reason = self:CanEditGroup(client, data.id)
        if ( !bAllowed ) then
            return false, reason
        end

        return self:Commit(client, "Rename group " .. name, function(layout)
            layout.groups[data.id].name = name
        end)
    end

    if ( action == "environment_update" ) then
        return self:UpdateEnvironment(client, data.values)
    end

    if ( action == "redo" ) then
        local stack = self.redo[client:SteamID64()] or {}
        local entry = stack[#stack]
        if ( !entry ) then
            return false, "@builder.server.nothing_to_redo"
        end

        local bPreviousReplay = self.bReplayingUndo
        self.bReplayingUndo = true
        local bSuccess, reason = self:Replay(client, entry, true)
        self.bReplayingUndo = bPreviousReplay

        if ( bSuccess ) then
            table.remove(stack)
            self:RegisterUndo(client, entry)
        end

        return bSuccess, reason
    end

    if ( action == "history_restore" ) then
        local entry

        for _, candidate in ipairs(self.layout.history) do
            if ( candidate.id == data.id ) then
                entry = candidate
                break
            end
        end

        if ( !entry ) then
            return false, "@builder.server.history_missing"
        end

        return self:Commit(client, "Restore history: " .. entry.label, function(layout)
            for _, change in ipairs(entry.patch) do
                layout[change.collection] = layout[change.collection] or {}
                local record = layout[change.collection][change.id] or change.before
                local bAllowed, reason = self:CanEditRecord(client, record)
                if ( !bAllowed ) then
                    return false, reason
                end

                if ( change.collection == "layers" ) then
                    bAllowed, reason = self:CanEditLayer(client, change.id)
                    if ( !bAllowed ) then
                        return false, reason
                    end
                end

                layout[change.collection][change.id] = change.before != false and table.Copy(change.before) or nil
            end
        end, self:GetRecordedOperation(entry))
    end

    if ( action == "snapshot_save" or action == "snapshot_restore" ) then
        return self:SnapshotAction(client, action, data.name)
    end

    if ( action == "goto" ) then
        if ( !client:HasPrivilege(MARAUTH_PRIV_NOCLIP) ) then
            return false, "@builder.server.teleport_privilege"
        end

        local record = self.layout.placements[data.id] or self.layout.zones[data.id]
        if ( !record ) then
            return false, "@builder.server.placement_missing"
        end

        local pos = record.pos or record.center or record.origin or record.mins and (record.mins + record.maxs) * 0.5
        if ( !pos ) then
            return false, "@builder.server.no_camera_position"
        end

        local trace = util.TraceHull({ start = pos + Vector(0, 0, 96), endpos = pos + Vector(0, 0, 96), mins = client:OBBMins(), maxs = client:OBBMaxs(), filter = client })
        if ( trace.StartSolid ) then
            return false, "@builder.server.destination_obstructed"
        end

        client:SetPos(trace.HitPos)
        return true
    end

    if ( action == "prefab_place" ) then
        local prefab = self.prefabs[data.id]
        if ( !prefab ) then
            return false, "@builder.server.unknown_prefab"
        end

        return self:PlaceCopies(client, prefab.records, prefab.constraints, data.pos, data.ang, vector_origin, angle_zero)
    end

    local records, reason = self:ValidateSelection(client, data.ids)
    if ( !records ) then
        return false, reason
    end

    if ( action == "rename" ) then
        local name = self:ValidateName(data.name)
        if ( !name or #records != 1 ) then
            return false, "@builder.server.rename_choose_one"
        end

        if ( !client:HasPrivilege(MARAUTH_PRIV_PROPERTY) ) then
            return false, "@builder.server.entity_properties_restricted"
        end

        return self:Commit(client, "Rename object", function(layout)
            layout.placements[records[1].id].name = name
        end)
    end

    if ( action == "duplicate" ) then
        local reference = self.layout.placements[data.reference or records[1].id]
        if ( !reference ) then
            return false, "@builder.server.unknown_reference"
        end

        return self:PlaceCopies(client, records, self.layout.constraints, data.pos or reference.pos + Vector(32, 0, 0), data.ang or reference.ang, reference.pos, reference.ang)
    end

    if ( action == "transform" ) then
        if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN) ) then
            return false, "@builder.server.requires_physgun_move"
        end

        local transformed, errorMessage = self:TransformRecords(records, data)
        if ( !transformed ) then
            return false, errorMessage
        end

        return self:Commit(client, "Align or move objects", function(layout)
            for _, record in ipairs(transformed) do
                layout.placements[record.id] = record
            end
        end)
    end

    if ( action == "prefab_save" ) then
        return self:SavePrefab(client, records, data.name)
    end

    if ( action == "group" or action == "ungroup" or action == "assign_layer" ) then
        local groupID = action == "group" and self:NewID() or nil
        local name = self:ValidateName(data.name)
        if ( action == "group" and !name ) then
            return false, "@builder.server.group_give_name"
        end

        if ( action == "assign_layer" and !self:GetLayer(data.layer) ) then
            return false, "@builder.server.unknown_layer"
        end

        return self:Commit(client, "Change object grouping", function(layout)
            if ( groupID ) then
                layout.groups[groupID] = { id = groupID, name = name, owner = client:SteamID64() }
            end

            for _, record in ipairs(records) do
                if ( action == "assign_layer" ) then
                    layout.placements[record.id].layer = data.layer
                else
                    layout.placements[record.id].group = groupID
                end
            end
        end)
    end

    return false, "@builder.server.unknown_action"
end

--- Saves a shared prefab stripped of external relationships and live gameplay state.
---@param client Player
---@param records table
---@param name string
---@return boolean
---@return string|nil
function BUILDER:SavePrefab(client, records, name)
    name = self:ValidateName(name)
    if ( !name ) then
        return false, "@builder.server.prefab_give_name"
    end

    local prefab = { id = self:NewID(), name = name, owner = client:SteamID64(), records = {}, constraints = {} }
    local reference = records[1]
    local selected = {}

    for _, source in ipairs(records) do
        local record = table.Copy(source)
        local adapter = self:GetAdapter(record)
        if ( adapter and adapter.Sanitize ) then
            adapter.Sanitize(record)
        end

        record.pos, record.ang = WorldToLocal(source.pos, source.ang, reference.pos, reference.ang)
        record.storageKey = nil
        record.group = nil
        record.owner = nil
        prefab.records[#prefab.records + 1] = record
        selected[record.id] = true
    end

    for _, record in ipairs(prefab.records) do
        if ( !selected[record.parent] ) then
            record.parent = nil
        end
    end

    for id, source in pairs(self.layout.constraints) do
        local bInternal = true
        for _, endpoint in pairs(source.Entity or {}) do
            if ( endpoint.World or !selected[endpoint.Index] ) then
                bInternal = false
                break
            end
        end

        if ( bInternal ) then
            local spec = table.Copy(source)
            for _, endpoint in pairs(spec.Entity or {}) do
                if ( isvector(endpoint.WPos) ) then
                    endpoint.WPos = WorldToLocal(endpoint.WPos, angle_zero, reference.pos, reference.ang)
                end
            end

            prefab.constraints[id] = spec
        end
    end

    local previous = self.prefabs
    self.prefabs = table.Copy(previous)
    self.prefabs[prefab.id] = prefab
    local path = marauth.util:BuildDataPath("build_prefabs")

    local encoded = self:EncodeValue(self.prefabs)
    if ( !marauth.util:WriteJSON(path .. ".pending.json", encoded) or !self:ValuesEqual(encoded, marauth.util:ReadJSON(path .. ".pending.json", true)) ) then
        self.prefabs = previous
        return false, "@builder.server.prefab_save_failed"
    end

    if ( file.Exists(path, "DATA") and !marauth.util:WriteJSON(path .. ".previous.json", self:EncodeValue(previous)) ) then
        self.prefabs = previous
        return false, "@builder.server.prefab_backup_failed"
    end

    file.Delete(path)
    file.Rename(path .. ".pending.json", path)

    if ( !self:ValuesEqual(encoded, marauth.util:ReadJSON(path, true)) ) then
        marauth.util:WriteJSON(path, self:EncodeValue(previous))
        self.prefabs = previous
        return false, "@builder.server.prefab_verify_failed"
    end

    self:SyncAll()

    return true, marauth.language:Pack("builder.server.prefab_saved", name)
end

--- Saves or restores a named snapshot through the same authorization and history path. Restores fire `CanPlayerRestoreBuilderSnapshot(client, name)` before the file is read, return false (and a reason) to refuse, and `OnBuilderSnapshotRestored(client, name)` after the restore commit succeeds.
---@param client Player
---@param action string
---@param name string
---@return boolean
---@return string|nil
function BUILDER:SnapshotAction(client, action, name)
    name = self:ValidateName(name)
    if ( !name ) then
        return false, "@builder.server.snapshot_give_name"
    end

    local path = self:GetSnapshotPath(name)

    if ( action == "snapshot_save" ) then
        local encoded = self:EncodeValue(self.layout)
        local bSaved = marauth.util:WriteJSON(path, encoded) and self:ValuesEqual(encoded, marauth.util:ReadJSON(path, true))
        if ( !bSaved ) then
            return false, "@builder.server.snapshot_verify_failed"
        end

        self:IndexSnapshot(name, encoded)
        self:SyncAll()
        return true, marauth.language:Pack("builder.server.snapshot_saved", name)
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerRestoreBuilderSnapshot", client, name)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@builder.server.snapshot_restore_blocked"
    end

    local raw = marauth.util:ReadJSON(path, true)
    local restored = self:DecodeValue(raw)
    if ( !self:ValidateLayout(restored) ) then
        return false, "@builder.server.invalid_snapshot"
    end

    for id in pairs(self.layout.layers) do
        local bAllowed, reason = self:CanEditLayer(client, id)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    local bRestored, restoreReason = self:Commit(client, "Restore snapshot " .. name, function(layout)
        for _, key in ipairs({ "placements", "constraints", "layers", "groups", "zones", "zoneSettings" }) do
            layout[key] = restored[key]
        end

        layout.environment = restored.environment or {}
    end)

    if ( bRestored ) then
        hook.Run("OnBuilderSnapshotRestored", client, name)
    end

    return bRestored, restoreReason
end
