local BUILDER = marauth.builder

local COLLECTIONS = { placements = true, zones = true }
local GUARD_COLLECTIONS = { placements = true, zones = true, constraints = true, groups = true, layers = true }

--- Reads a registered authored field without traversing entity or gameplay tables.
local function ReadPath(record, path)
    local value = record
    for part in string.gmatch(path, "[^.]+") do
        if ( !istable(value) ) then
            return nil
        end

        value = value[part]
    end

    return value
end

--- Writes a registered authored field while retaining unrelated configuration.
local function WritePath(record, path, value)
    local parts = string.Explode(".", path)
    local parent = record
    for i = 1, #parts - 1 do
        parent[parts[i]] = istable(parent[parts[i]]) and parent[parts[i]] or {}
        parent = parent[parts[i]]
    end

    parent[parts[#parts]] = value
end

--- Tests bounded scalar values accepted by typed authored maps.
local function IsScalar(value)
    return isbool(value) or isstring(value) and #value <= 512 or isnumber(value) and value == value and math.abs(value) <= 1000000
end

--- Projects typed scalar entries while retaining nested server-authored structures elsewhere.
local function ScalarMap(source)
    local result = {}
    for key, value in pairs(istable(source) and source or {}) do
        if ( (isstring(key) or isnumber(key)) and IsScalar(value) ) then
            result[key] = value
        end
    end

    return result
end

--- Computes world bounds from the editor's local authored model bounds.
local function WorldBounds(builder, record)
    if ( record.type and record.flags ) then
        if ( record.type == "box" ) then
            return record.mins, record.maxs
        end

        local origin = record.center or record.origin
        local radius = record.radius or 0
        local extent = Vector(radius, radius, radius)
        return origin - extent, origin + extent
    end

    local mins, maxs = builder:GetEditorBounds(record)
    local worldMins = Vector(math.huge, math.huge, math.huge)
    local worldMaxs = Vector(-math.huge, -math.huge, -math.huge)
    for x = 0, 1 do
        for y = 0, 1 do
            for z = 0, 1 do
                local point = LocalToWorld(Vector(x == 0 and mins.x or maxs.x, y == 0 and mins.y or maxs.y, z == 0 and mins.z or maxs.z), angle_zero, record.pos, record.ang)
                worldMins.x, worldMins.y, worldMins.z = math.min(worldMins.x, point.x), math.min(worldMins.y, point.y), math.min(worldMins.z, point.z)
                worldMaxs.x, worldMaxs.y, worldMaxs.z = math.max(worldMaxs.x, point.x), math.max(worldMaxs.y, point.y), math.max(worldMaxs.z, point.z)
            end
        end
    end

    return worldMins, worldMaxs
end

--- Returns the geometric anchor used for authored transforms.
local function Anchor(record)
    return record.pos or record.center or record.origin or record.mins and (record.mins + record.maxs) * 0.5
end

--- Revalidates a type's capabilities and server rules against a proposed authored record.
---@param record table
---@param client Player
---@param action string
---@param values? table
---@param previous? table
---@return boolean
---@return string|nil
function BUILDER:ValidateEditorOperation(record, client, action, values, previous)
    local operations = self:GetEditorOperations(record)
    local definition = self.editorTypes[self:ResolveEditorType(record)] or self.editorTypes.entity
    local label = definition and definition.label or "@builder.server.this_object"

    if ( operations[action] == false ) then
        return false, marauth.language:Pack("builder.server.action_unsupported", label, action)
    end

    if ( previous ) then
        local bMoved = !self:ValuesEqual(Anchor(previous), Anchor(record))
        local bRotated = !self:ValuesEqual(previous.ang or angle_zero, record.ang or angle_zero)
        local bResized = !self:ValuesEqual(previous.radius, record.radius) or !self:ValuesEqual(previous.appearance and previous.appearance.scale, record.appearance and record.appearance.scale)

        if ( record.type == "box" and previous.mins and previous.maxs ) then
            bResized = bResized or !self:ValuesEqual(previous.maxs - previous.mins, record.maxs - record.mins)
        end

        if ( bMoved and !operations.move or bRotated and !operations.rotate or bResized and !operations.resize ) then
            return false, marauth.language:Pack("builder.server.transform_unsupported", label)
        end
    end

    if ( definition and isfunction(definition.Validate) ) then
        local bCalled, bAllowed, reason = pcall(definition.Validate, table.Copy(record), client, action, table.Copy(values or {}), previous and table.Copy(previous))
        if ( !bCalled ) then
            marauth.util:PrintWarning("[Build Editor] " .. tostring(bAllowed))
            return false, marauth.language:Pack("builder.server.validate_failed", label)
        end

        if ( bAllowed == false ) then
            return false, isstring(reason) and reason or marauth.language:Pack("builder.server.edit_rejected", label)
        end
    end

    return true
end

--- Validates every proposed record before handing its changes to the central saved-layout transaction.
---@param client Player
---@param label string
---@param updates table
---@param action string
---@param values table
---@param operation? table
---@return boolean
---@return string|nil
function BUILDER:CommitEditorRecords(client, label, updates, action, values, operation)
    for _, item in pairs(updates) do
        local previous = self.layout[item.collection] and self.layout[item.collection][item.record.id]
        local bAllowed, reason = self:ValidateEditorOperation(item.record, client, action, values, previous)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    operation = operation and table.Copy(operation) or {}
    operation.editorAction = action

    return self:Commit(client, label, function(layout)
        for _, item in pairs(updates) do
            layout[item.collection][item.record.id] = item.record
        end
    end, operation)
end

--- Supplies editor provenance to an existing transaction while restoring its surrounding authoring context.
---@param action string
---@param callback function
---@return boolean
---@return string|nil
---@return table|nil created References to any copies the callback made.
function BUILDER:RunEditorCommitAction(action, callback)
    local previous = self.nativeOperation
    self.nativeOperation = table.Copy(previous or {})
    self.nativeOperation.editorAction = action

    local bCalled, bSuccess, reason, created = pcall(callback)
    self.nativeOperation = previous

    if ( !bCalled ) then
        return false, tostring(bSuccess)
    end

    return bSuccess, reason, created
end

--- Checks transformed copies using their destination coordinates before the existing duplicator transaction.
---@param client Player
---@param records table
---@param constraints table
---@param position Vector
---@param angles Angle
---@param origin Vector
---@param orientation Angle
---@param action string
---@param values table
---@return boolean
---@return string|nil
---@return table|nil created References to the copies, for the editor to select.
function BUILDER:PlaceEditorCopies(client, records, constraints, position, angles, origin, orientation, action, values)
    if ( !isvector(position) or !isangle(angles) or !isvector(origin) or !isangle(orientation) or !self:IsFiniteTransform(position) or !self:IsFiniteTransform(angles) or !self:IsFiniteTransform(origin) or !self:IsFiniteTransform(orientation) ) then
        return false, "@builder.server.invalid_duplication_transform"
    end

    for _, source in ipairs(records) do
        local record = table.Copy(source)
        local localPos, localAng = WorldToLocal(source.pos, source.ang or angle_zero, origin, orientation)
        record.pos, record.ang = LocalToWorld(localPos, localAng, position, angles)
        record.owner = client:SteamID64()
        record.creatorName = client:Nick()
        record.layer = self:GetState(client).layer
        record.storageKey = nil
        local bAllowed, reason = self:ValidateEditorOperation(record, client, action, values)
        if ( !bAllowed ) then
            return false, reason
        end
    end

    return self:RunEditorCommitAction(action, function()
        return self:PlaceCopies(client, records, constraints, position, angles, origin, orientation)
    end)
end

--- Returns only registered authoring values for an inspector.
---@param record table
---@return table
function BUILDER:GetEditorValues(record)
    local values = {}
    local profileKey = record.lootType
    local profile = profileKey and marauth.lootable and marauth.lootable:GetType(profileKey)
    if ( !profile and record.class == "marauth_base_lootable" and marauth.lootable ) then
        profileKey = marauth.lootable:GetTypeForModel(record.model)
        profile = marauth.lootable:GetType(profileKey)
    end

    for _, field in ipairs(self:GetEditorFields(record)) do
        local value = ReadPath(record, field.path or field.id)
        if ( field.id == "model" and record.kind == "npc" ) then
            value = record.config and record.config.model or value
        end

        if ( field.id == "npcDefinition" ) then
            value = record.defKey or value
        end

        if ( field.id == "lootType" and value == nil and profile ) then
            value = profileKey
        end

        if ( field.effect ) then
            value = istable(record.data and record.data[field.effect])
        end

        if ( value == nil and profile and string.StartWith(field.path or "", "lootOverrides.") ) then
            value = profile[string.sub(field.path, 15)]
        end

        if ( field.list ) then
            value = istable(value) and table.concat(value, ", ") or ""
        end

        if ( field.type == "typed_map" ) then
            value = ScalarMap(value)
        end

        if ( value == nil ) then
            value = field.default
        end

        if ( field.type == "string" and !isstring(value) ) then
            value = ""
        end

        if ( value != nil ) then
            values[field.id] = self:DecodeValue(self:EncodeValue(value))
        end
    end

    local definition = self.editorTypes[self:ResolveEditorType(record)]
    if ( definition and isfunction(definition.GetValues) ) then
        definition.GetValues(record, values)
    end

    return values
end

--- Collects dependencies whose concurrent changes invalidate an inspector draft.
---@param collection string
---@param id string
---@return table
function BUILDER:GetEditorGuards(collection, id)
    local guards, selected = {}, {}
    local function Add(bucket, key)
        if ( !key or !self.layout[bucket] or !self.layout[bucket][key] ) then
            return
        end

        local identity = bucket .. ":" .. key
        if ( selected[identity] ) then
            return
        end

        selected[identity] = true
        guards[#guards + 1] = { collection = bucket, id = key, token = self:GetEditorToken(bucket, key) }
    end

    Add(collection, id)
    local record = self.layout[collection] and self.layout[collection][id]
    if ( !record ) then
        return guards
    end

    Add("layers", record.layer or "base")
    Add("groups", record.group)

    if ( collection == "zones" ) then
        for key, sibling in pairs(self.layout.zones) do
            if ( record.logicalID and sibling.logicalID == record.logicalID ) then
                Add("zones", key)
            end
        end
    else
        Add("placements", record.parent)

        for key, sibling in pairs(self.layout.placements) do
            if ( sibling.parent == id or record.group and sibling.group == record.group ) then
                Add("placements", key)
            end
        end

        for key, constraint in pairs(self.layout.constraints) do
            local bConnected = false
            for _, endpoint in pairs(constraint.Entity or {}) do
                bConnected = bConnected or !endpoint.World and endpoint.Index == id
            end

            if ( !bConnected ) then
                continue
            end

            Add("constraints", key)

            for _, endpoint in pairs(constraint.Entity or {}) do
                if ( !endpoint.World ) then
                    Add("placements", endpoint.Index)
                end
            end
        end
    end

    table.sort(guards, function(left, right)
        return left.collection .. ":" .. left.id < right.collection .. ":" .. right.id
    end)

    return guards
end

--- Fingerprints an inspector's complete authored dependency closure.
---@param collection string
---@param id string
---@return string
function BUILDER:GetEditorGuardToken(collection, id)
    return util.CRC(util.TableToJSON(self:GetEditorGuards(collection, id)) or "")
end

--- Rechecks expected tokens, ownership, and any inspector dependency guards.
---@param client Player
---@param targets table
---@param guards? table
---@return table|nil
---@return string|nil
function BUILDER:ValidateEditorTargets(client, targets, guards)
    if ( !istable(targets) or #targets < 1 or #targets > MARAUTH_BUILDER_SELECTION_LIMIT ) then
        return nil, marauth.language:Pack("builder.server.select_limit_objects", MARAUTH_BUILDER_SELECTION_LIMIT)
    end

    local records, seen = {}, {}
    for _, target in ipairs(targets) do
        if ( !istable(target) or !COLLECTIONS[target.collection] or !isstring(target.id) or !isstring(target.token) ) then
            return nil, "@builder.server.invalid_editor_selection"
        end

        local record = self.layout[target.collection][target.id]
        local identity = target.collection .. ":" .. target.id
        if ( !record or seen[identity] or self:GetEditorToken(target.collection, target.id) != target.token ) then
            return nil, "@builder.server.selection_changed_refresh"
        end

        if ( target.guardToken and self:GetEditorGuardToken(target.collection, target.id) != target.guardToken ) then
            return nil, "@builder.server.connected_changed_refresh"
        end

        local bAllowed, reason = self:CanEditRecord(client, record)
        if ( !bAllowed ) then
            return nil, reason
        end

        seen[identity] = true
        records[#records + 1] = { collection = target.collection, record = record }
    end

    if ( guards != nil and (!istable(guards) or #guards > 1024) ) then
        return nil, "@builder.server.invalid_editor_guards"
    end

    for _, guard in ipairs(guards or {}) do
        if ( !istable(guard) or !GUARD_COLLECTIONS[guard.collection] or !isstring(guard.id) or !isstring(guard.token) or self:GetEditorToken(guard.collection, guard.id) != guard.token ) then
            return nil, "@builder.server.related_changed_refresh"
        end
    end

    return records
end

--- Validates one typed field against the registered authoring schema.
---@param field table
---@param value any
---@param record table
---@return any
---@return string|nil
function BUILDER:ValidateEditorValue(field, value, record)
    if ( field.readOnly ) then
        return nil, marauth.language:Pack("builder.server.field_locked", field.label)
    end

    if ( field.type == "string" ) then
        if ( !isstring(value) or #value > (field.maximum or 512) or string.find(value, "%z") ) then
            return nil, marauth.language:Pack("builder.server.field_invalid", field.label)
        end
    elseif ( field.type == "number" ) then
        if ( !isnumber(value) or value != value or math.abs(value) == math.huge or value < (field.minimum or -1000000) or value > (field.maximum or 1000000) or field.integer and value != math.floor(value) ) then
            return nil, marauth.language:Pack("builder.server.field_invalid", field.label)
        end
    elseif ( field.type == "boolean" ) then
        if ( !isbool(value) ) then
            return nil, marauth.language:Pack("builder.server.field_invalid", field.label)
        end
    elseif ( field.type == "vector" or field.type == "angle" ) then
        if ( field.type == "vector" and !isvector(value) or field.type == "angle" and !isangle(value) or !self:IsFiniteTransform(value) ) then
            return nil, marauth.language:Pack("builder.server.field_invalid", field.label)
        end
    elseif ( field.type == "color" ) then
        if ( !IsColor(value) ) then
            return nil, marauth.language:Pack("builder.server.field_invalid", field.label)
        end

        for _, component in ipairs({ value.r, value.g, value.b, value.a }) do
            if ( !isnumber(component) or component != component or component < 0 or component > 255 ) then
                return nil, "@builder.server.invalid_color"
            end
        end
    elseif ( field.type == "choice" ) then
        local bKnown = false
        if ( field.registry ) then
            local registryName = field.registry == "role" and (record.config and record.config.roleKind or "faction") or field.registry
            local registry = registryName == "loot" and marauth.lootable or registryName == "resource" and marauth.gathering or registryName == "station" and marauth.crafting or marauth[registryName]
            if ( registryName == "loot" ) then
                bKnown = registry and registry:GetType(value) != nil
            elseif ( registryName == "station" ) then
                bKnown = registry and registry:GetWorkbench(value) != nil
            elseif ( registryName == "resource" ) then
                bKnown = registry and registry.types[value] != nil
            else
                bKnown = registry and registry:Get(value) != nil
            end
        else
            for _, choice in ipairs(field.choices or {}) do
                bKnown = bKnown or value == choice.value
            end
        end

        if ( !bKnown ) then
            return nil, marauth.language:Pack("builder.server.choose_registered", field.label)
        end
    elseif ( field.type == "typed_map" ) then
        if ( !istable(value) or table.Count(value) > 64 ) then
            return nil, "@builder.server.typed_map_limit"
        end

        local normalized = {}
        for key, child in pairs(value) do
            if ( field.numericKeys ) then
                key = tonumber(key)
                if ( !key or key != math.floor(key) or key < 0 or key > 63 ) then
                    return nil, "@builder.server.invalid_appearance_index"
                end
            elseif ( !isstring(key) or #key < 1 or #key > 64 or !string.match(key, "^[%w_.%-]+$") ) then
                return nil, "@builder.server.typed_key_characters"
            end

            if ( !IsScalar(child) or field.valueType == "number" and (!isnumber(child) or child < (field.minimum or 0) or child > (field.maximum or 255) or (field.integer or field.numericKeys) and child != math.floor(child)) or field.valueType == "string" and !isstring(child) ) then
                return nil, "@builder.server.invalid_typed_value"
            end

            if ( field.registry and (!marauth[field.registry] or !marauth[field.registry]:Get(key)) ) then
                return nil, marauth.language:Pack("builder.server.unknown_registry", field.registry, tostring(key))
            end

            normalized[key] = child
        end

        value = normalized
    else
        return nil, "@builder.server.unsupported_field"
    end

    if ( field.list ) then
        local entries = {}
        for _, entry in ipairs(string.Explode(",", value)) do
            entry = string.Trim(entry)
            if ( entry == "" ) then
                continue
            end

            if ( #entry > 96 or #entries >= 32 ) then
                return nil, "@builder.server.list_too_large"
            end

            if ( field.registry and (!marauth[field.registry] or !marauth[field.registry]:Get(entry)) ) then
                return nil, marauth.language:Pack("builder.server.unknown_registry", field.registry, entry)
            end

            entries[#entries + 1] = entry
        end

        value = entries
    end

    return self:DecodeValue(self:EncodeValue(value))
end

--- Applies typed authored settings to a copied record before transaction validation.
---@param record table
---@param values table
---@return table|nil
---@return string|nil
function BUILDER:UpdateEditorRecord(record, values)
    if ( !istable(values) or table.Count(values) > 64 ) then
        return nil, "@builder.server.invalid_authored_settings"
    end

    local result = table.Copy(record)
    local fields = {}
    local orderedFields = self:GetEditorFields(record)
    local effectChanges = {}

    for _, field in ipairs(orderedFields) do
        fields[field.id] = field
    end

    for id in pairs(values) do
        if ( !fields[id] ) then
            return nil, marauth.language:Pack("builder.server.unknown_authored_field", tostring(id))
        end
    end

    for _, field in ipairs(orderedFields) do
        local id, value = field.id, values[field.id]
        if ( value == nil ) then
            continue
        end

        local normalized, reason = self:ValidateEditorValue(field, value, result)
        if ( reason ) then
            return nil, reason
        end

        if ( field.bVirtual ) then
            continue
        elseif ( field.effect ) then
            effectChanges[field.effect] = normalized
        elseif ( field.type == "typed_map" ) then
            local current = ReadPath(result, field.path or field.id)
            local combined = {}
            for key, child in pairs(istable(current) and current or {}) do
                if ( !IsScalar(child) ) then
                    combined[key] = child
                end
            end

            for key, child in pairs(normalized) do
                combined[key] = child
            end

            WritePath(result, field.path or field.id, combined)
        else
            WritePath(result, field.path or field.id, normalized)
        end
    end

    if ( next(effectChanges) ) then
        result.data = result.data or {}
        for id, enabled in pairs(effectChanges) do
            result.data[id] = enabled and (result.data[id] or {}) or nil
        end
    end

    local definition = self.editorTypes[self:ResolveEditorType(record)]
    if ( definition and isfunction(definition.ApplyValues) ) then
        local reason = definition.ApplyValues(record, result, values)
        if ( isstring(reason) ) then
            return nil, reason
        end
    end

    if ( values.model != nil ) then
        if ( !string.match(result.model, "^models/[^%z]+%.mdl$") or !util.IsValidModel(result.model) ) then
            return nil, "@builder.server.model_unavailable"
        end

        if ( result.dupe ) then
            result.dupe.Model = result.model
        end

        if ( result.kind == "npc" ) then
            result.config.model = result.model
        end
    end

    if ( result.kind == "npc" ) then
        local config = table.Copy(result.config or {})
        local defKey = result.defKey or config.defKey
        if ( defKey ) then
            local template = marauth.npc:GetDefinition(defKey)
            if ( !template ) then
                return nil, "@builder.server.npc_template_unavailable"
            end

            config = table.Merge(table.Copy(template), config)
        end

        local implementation = marauth.npc:GetType(config.type)
        if ( !implementation ) then
            return nil, "@builder.server.npc_behavior_unavailable"
        end

        if ( implementation.validate ) then
            local bValid, reason = implementation.validate(config)
            if ( bValid == false ) then
                return nil, reason
            end
        end
    end

    if ( self:ResolveEditorType(result) == "resource" and values.resourceType != nil ) then
        result.resourceType = result.config.resourceType

        if ( result.dupe ) then
            result.dupe.resourceType = result.config.resourceType
        end
    end

    if ( result.kind == "spawn" ) then
        local config = result.config or {}
        local registry = config.roleKind == "faction" and marauth.faction or config.roleKind == "class" and marauth.class
        if ( !registry or !registry:Get(config.roleID) or !self:ValidateName(config.label) ) then
            return nil, "@builder.server.spawn_role_choose"
        end
    end

    if ( result.type and result.flags ) then
        local bValid, reason = marauth.zone:ValidateSpec(result)
        if ( !bValid ) then
            return nil, reason
        end
    end

    if ( values.name != nil and !self:ValidateName(result.name) ) then
        return nil, "@builder.server.object_give_name"
    end

    return result
end

--- Expands linked effect edits and rejects any protected sibling before changing the draft.
---@param client Player
---@param selected table
---@param values table
---@return table|nil
---@return string|nil
function BUILDER:PrepareEditorUpdates(client, selected, values)
    local updates = {}
    local shared = values.name != nil or values.priority != nil or values.flags != nil or values.data != nil or values.categories != nil or values.safezone != nil or values.enabled != nil
    for key in pairs(values) do
        shared = shared or isstring(key) and (string.StartWith(key, "radiation") or string.StartWith(key, "restricted") or string.StartWith(key, "ambience") or string.StartWith(key, "falldamage"))
    end

    for _, field in ipairs(self.zoneFields) do
        shared = shared or values[field.id] != nil and isstring(field.path) and (string.StartWith(field.path, "data.") or string.StartWith(field.path, "flags."))
    end

    for _, item in ipairs(selected) do
        local updated, reason = self:UpdateEditorRecord(item.record, values)
        if ( !updated ) then
            return nil, reason
        end

        updates[item.collection .. ":" .. updated.id] = { collection = item.collection, record = updated }
    end

    for _, item in ipairs(selected) do
        local updated = updates[item.collection .. ":" .. item.record.id].record
        if ( item.collection != "zones" or !shared or !updated.logicalID ) then
            continue
        end

        for id, sibling in pairs(self.layout.zones) do
            if ( sibling.logicalID != updated.logicalID or id == updated.id ) then
                continue
            end

            local bAllowed, errorText = self:CanEditRecord(client, sibling)
            if ( !bAllowed ) then
                return nil, errorText
            end

            local existing = updates["zones:" .. id]
            local copy = existing and existing.record or table.Copy(sibling)
            copy.name, copy.priority, copy.flags, copy.data, copy.enabled = updated.name, updated.priority, table.Copy(updated.flags), table.Copy(updated.data), updated.enabled
            updates["zones:" .. id] = { collection = "zones", record = copy }
        end
    end

    return updates
end

--- Derives rigid placement and zone transforms from the authored originals.
---@param selected table
---@param values table
---@return table|nil
---@return string|nil
function BUILDER:PrepareEditorTransform(selected, values)
    if ( !self:IsFiniteTransform(values.pos) or !isvector(values.pos) or !isangle(values.ang) or !self:IsFiniteTransform(values.ang) or !isvector(values.pivot) or !self:IsFiniteTransform(values.pivot) or !isangle(values.pivotAng) or !self:IsFiniteTransform(values.pivotAng) ) then
        return nil, "@builder.server.invalid_editor_transform"
    end

    local scale = values.scale or 1
    if ( !isnumber(scale) or scale != scale or scale < 0.05 or scale > 16 ) then
        return nil, "@builder.server.invalid_transform_scale"
    end

    local bRotated = math.abs(math.AngleDifference(values.ang.p, values.pivotAng.p)) > 0.001 or math.abs(math.AngleDifference(values.ang.y, values.pivotAng.y)) > 0.001 or math.abs(math.AngleDifference(values.ang.r, values.pivotAng.r)) > 0.001
    local result = {}
    for _, item in ipairs(selected) do
        local record = table.Copy(item.record)
        if ( item.collection == "zones" and record.type == "box" and bRotated ) then
            return nil, "@builder.server.box_zone_grid"
        end

        local anchor = Anchor(record)
        local point, orientation = WorldToLocal(anchor, record.ang or angle_zero, values.pivot, values.pivotAng)
        local targetPos, targetAng = LocalToWorld(point * scale, orientation, values.pos, values.ang)
        if ( item.collection == "placements" ) then
            record.pos, record.ang = targetPos, targetAng

            if ( scale != 1 ) then
                if ( record.kind == "spawn" ) then
                    return nil, "@builder.server.spawn_no_scale"
                end

                record.appearance = record.appearance or {}
                record.appearance.scale = (record.appearance.scale or 1) * scale
                if ( record.appearance.scale < 0.05 or record.appearance.scale > 16 ) then
                    return nil, "@builder.server.model_scale_range"
                end
            end
        elseif ( record.type == "box" ) then
            local half = (record.maxs - record.mins) * (0.5 * scale)
            record.mins, record.maxs = targetPos - half, targetPos + half
        else
            if ( record.center ) then
                record.center = targetPos
            else
                record.origin = targetPos
            end

            if ( record.radius ) then
                record.radius = record.radius * scale
            end
        end

        if ( !self:IsFiniteTransform(targetPos) or !self:IsFiniteTransform(targetAng) ) then
            return nil, "@builder.server.transform_outside_bounds"
        end

        if ( item.collection == "zones" ) then
            local bValid, reason = marauth.zone:ValidateSpec(record)
            if ( !bValid ) then
                return nil, reason
            end
        end

        result[#result + 1] = { collection = item.collection, record = record }
    end

    return result
end

--- Validates and saves environment properties. A blank property is cleared, so whatever reads it falls back to its default.
---@param client Player
---@param values table Field ids mapped to their new values.
---@return boolean
---@return string|nil
function BUILDER:UpdateEnvironment(client, values)
    if ( !istable(values) or table.Count(values) > 64 ) then
        return false, "@builder.server.invalid_environment"
    end

    local fields = {}
    local stored = table.Copy(self:GetEnvironment())

    for _, field in ipairs(self.environmentFields) do
        fields[field.id] = field
    end

    for id, value in pairs(values) do
        local field = fields[id]

        if ( !field ) then
            return false, marauth.language:Pack("builder.server.unknown_environment", tostring(id))
        end

        local normalized, reason = self:ValidateEditorValue(field, value, {})

        if ( reason ) then
            return false, reason
        end

        if ( isstring(normalized) ) then
            normalized = string.Trim(normalized)
        end

        if ( normalized == "" ) then
            normalized = nil
        end

        stored[id] = normalized
    end

    return self:Commit(client, "Edit environment properties", function(layout)
        layout.environment = layout.environment or {}
        layout.environment.map = { id = "map", name = "Environment properties", owner = "shared", values = stored }
    end)
end

--- Creates an authored object from a current server-owned catalogue entry. Fires `CanPlayerPlaceBuilderObject(client, entry, pos, ang)` before anything is written, return false (and a reason) to refuse, and `OnBuilderObjectPlaced(client, record, collection)` after a single object's commit succeeds (prefab placements do not fire it).
---@param client Player
---@param values table
---@return boolean
---@return string|nil
function BUILDER:CreateEditorObject(client, values)
    if ( !isstring(values.catalogId) ) then
        return false, "@builder.server.choose_catalogue_object"
    end

    local entry = self:GetEditorCatalogueEntry(client, values.catalogId)
    if ( !entry or values.type and values.type != entry.type ) then
        return false, "@builder.server.catalogue_entry_missing"
    end

    local state = self:GetState(client)
    if ( !self:IsLayerEnabled(state.layer) ) then
        return false, "@builder.server.enable_selected_layer"
    end

    local pos, ang = values.pos or vector_origin, values.ang or angle_zero
    if ( !isvector(pos) or !isangle(ang) or !self:IsFiniteTransform(pos) or !self:IsFiniteTransform(ang) ) then
        return false, "@builder.server.invalid_placement_transform"
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerPlaceBuilderObject", client, entry, pos, ang)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@builder.server.object_not_placeable"
    end

    if ( entry.type == "prefab" ) then
        local prefab = self.prefabs[entry.definition]
        if ( !prefab ) then
            return false, "@builder.server.prefab_unavailable"
        end

        return self:PlaceEditorCopies(client, prefab.records, prefab.constraints, pos, ang, vector_origin, angle_zero, "create", values)
    end

    local record = {
        id = self:NewID(),
        class = entry.class,
        name = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, entry.name),
        model = entry.model,
        pos = pos,
        ang = ang,
        owner = client:SteamID64(),
        creatorName = client:Nick(),
        layer = state.layer,
        frozen = true,
        appearance = { skin = 0, scale = 1, color = Color(255, 255, 255) }
    }

    if ( istable(entry.record) ) then
        local identity = record
        record = self:DecodeValue(self:EncodeValue(entry.record))
        record.id = identity.id
        record.owner = identity.owner
        record.creatorName = identity.creatorName
        record.layer = identity.layer
        record.pos = pos
        record.ang = ang
        record.class = entry.class or record.class
        record.model = entry.model or record.model
        record.name = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, entry.name)
        record.group = nil
        record.parent = nil
        record.storageKey = nil
    end

    hook.Run("MarauthBuilderInitializeRecord", record, entry, client)
    local collection = "placements"
    if ( string.StartWith(entry.type, "zone_") ) then
        collection = "zones"
        record = {
            id = "zone." .. record.id,
            type = string.sub(entry.type, 6),
            name = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, entry.name),
            priority = 0,
            flags = {},
            data = {},
            owner = record.owner,
            creatorName = record.creatorName,
            layer = record.layer,
            enabled = true
        }

        if ( record.type == "box" ) then
            record.mins, record.maxs = pos - Vector(32, 32, 32), pos + Vector(32, 32, 32)
        elseif ( record.type == "sphere" ) then
            record.center, record.radius = pos, 128
        else
            record.origin, record.radius = pos, 512
        end
    elseif ( entry.type == "npc" ) then
        local definition = marauth.npc:GetDefinition(entry.definition)
        if ( !definition ) then
            return false, "@builder.server.npc_template_missing"
        end

        record.kind, record.defKey, record.npcID = "npc", entry.definition, "build." .. record.id
        record.config = self:DecodeValue(self:EncodeValue(definition))
        record.config.defKey = entry.definition
    elseif ( entry.type == "lootable" ) then
        record.kind, record.lootType = "lootable", entry.definition
    elseif ( entry.type == "spawn" ) then
        record.kind = "spawn"
        record.config = { roleKind = entry.defaults.roleKind, roleID = entry.definition, label = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, entry.name) }
    elseif ( entry.type == "crafting" ) then
        local stored = scripted_ents.GetStored(entry.class)
        record.dupe = { stationID = stored and stored.t.stationID }
    elseif ( entry.type == "resource" ) then
        record.config = { resourceType = entry.definition }
    end

    local authored = {}
    for key, value in pairs(values) do
        if ( key != "catalogId" and key != "type" and key != "pos" and key != "ang" ) then
            authored[key] = value
        end
    end

    local defaults, defaultReason = self:UpdateEditorRecord(record, entry.editorDefaults or {})
    if ( !defaults ) then
        return false, defaultReason
    end

    local updated, reason = self:UpdateEditorRecord(defaults, authored)
    if ( !updated ) then
        return false, reason
    end

    if ( collection == "placements" and (entry.type == "prop" or entry.type == "lootable") and (!isstring(updated.model) or !util.IsValidModel(updated.model)) ) then
        return false, "@builder.server.choose_available_model"
    end

    local bPlaced, placeReason = self:CommitEditorRecords(client, "Place " .. tostring(updated.name), { { collection = collection, record = updated } }, "create", values)
    if ( bPlaced ) then
        hook.Run("OnBuilderObjectPlaced", client, updated, collection)
    end

    return bPlaced, placeReason
end

--- Runs one conflict-checked authoring operation through the existing saved-layout transaction. Fires `CanPlayerEditBuilderObjects(client, action, selected)` once the selection is validated, where `action` is one of update, transform, align, group, layer, duplicate, delete or prefab_save and `selected` is a list of `{ collection, record }`; return false (and a reason) to refuse. Successful deletes also fire `OnBuilderObjectsDeleted(client, removed)` with the same list.
---@param client Player
---@param payload table
---@return boolean
---@return string|nil
---@return table|nil created References to any copies it made.
function BUILDER:RunEditorOperation(client, payload)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !self.layout or self.readOnly ) then
        return false, "@builder.server.enter_build_permission"
    end

    if ( !istable(payload) or !isstring(payload.action) or !istable(payload.values or {}) ) then
        return false, "@builder.server.invalid_editor_operation"
    end

    local action, values = payload.action, payload.values or {}
    if ( action == "create" ) then
        return self:CreateEditorObject(client, values)
    end

    local selected, reason = self:ValidateEditorTargets(client, payload.targets, payload.guards)
    if ( !selected ) then
        return false, reason
    end

    local bHookAllowed, hookReason = hook.Run("CanPlayerEditBuilderObjects", client, action, selected)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or "@builder.server.edit_not_allowed"
    end

    local placementIDs, records, bPlacements, bZones = {}, {}, false, false
    for _, item in ipairs(selected) do
        if ( action != "update" and action != "transform" and action != "align" and action != "duplicate" and action != "group" and action != "layer" ) then
            local bAllowed, errorText = self:ValidateEditorOperation(item.record, client, action, values)
            if ( !bAllowed ) then
                return false, errorText
            end
        end

        bPlacements = bPlacements or item.collection == "placements"
        bZones = bZones or item.collection == "zones"
        records[#records + 1] = item.record

        if ( item.collection == "placements" ) then
            placementIDs[#placementIDs + 1] = item.record.id
        end
    end

    if ( action == "prefab_save" ) then
        if ( bZones ) then
            return false, "@builder.server.prefab_entities_only"
        end

        return self:SavePrefab(client, records, values.name)
    end

    if ( action == "duplicate" and bPlacements and !bZones ) then
        local pos = values.pos or Anchor(records[1]) + Vector(32, 0, 0)
        local ang = values.ang or records[1].ang
        return self:PlaceEditorCopies(client, records, self.layout.constraints, pos, ang, values.pivot or records[1].pos, values.pivotAng or records[1].ang, "duplicate", values)
    end

    if ( action == "delete" and bPlacements and !bZones ) then
        local bDeleted, deleteReason = self:RunEditorCommitAction(action, function()
            return self:DeleteSelection(client, placementIDs)
        end)

        if ( bDeleted ) then
            hook.Run("OnBuilderObjectsDeleted", client, selected)
        end

        return bDeleted, deleteReason
    end

    if ( action == "update" ) then
        local typeID = self:ResolveEditorType(records[1])
        for _, record in ipairs(records) do
            if ( !self:AreEditorTypesCompatible(typeID, self:ResolveEditorType(record)) ) then
                return false, "@builder.server.choose_matching_types"
            end
        end

        local updates, errorText = self:PrepareEditorUpdates(client, selected, values)
        if ( !updates ) then
            return false, errorText
        end

        return self:CommitEditorRecords(client, "Edit object settings", updates, action, values, { property = "marauth_build" })
    end

    if ( action == "transform" ) then
        local updates, errorText = self:PrepareEditorTransform(selected, values)
        if ( !updates ) then
            return false, errorText
        end

        return self:CommitEditorRecords(client, "Move editor selection", updates, action, values)
    end

    if ( action == "align" ) then
        local reference = values.reference
        if ( !istable(reference) ) then
            return false, "@builder.server.choose_alignment_reference"
        end

        local references, errorText = self:ValidateEditorTargets(client, { reference })
        if ( !references ) then
            return false, errorText
        end

        local axis = values.axis
        if ( axis != "x" and axis != "y" and axis != "z" ) then
            return false, "@builder.server.choose_alignment_axis"
        end

        local mode = values.mode or "origin"
        if ( mode != "origin" and mode != "center" and mode != "min" and mode != "max" ) then
            return false, "@builder.server.choose_alignment_mode"
        end

        local refRecord = references[1].record
        local mins, maxs = WorldBounds(self, refRecord)
        local destination = mode == "origin" and Anchor(refRecord)[axis] or mode == "min" and mins[axis] or mode == "max" and maxs[axis] or (mins[axis] + maxs[axis]) * 0.5
        local updates = {}
        for _, item in ipairs(selected) do
            local record = table.Copy(item.record)
            local lower, upper = WorldBounds(self, record)
            local anchor = Anchor(record)
            local coordinate = mode == "origin" and anchor[axis] or mode == "min" and lower[axis] or mode == "max" and upper[axis] or (lower[axis] + upper[axis]) * 0.5
            local delta = Vector(0, 0, 0)
            delta[axis] = destination - coordinate

            if ( item.collection == "placements" ) then
                record.pos = record.pos + delta
            elseif ( record.type == "box" ) then
                record.mins, record.maxs = record.mins + delta, record.maxs + delta
            elseif ( record.center ) then
                record.center = record.center + delta
            else
                record.origin = record.origin + delta
            end

            updates[#updates + 1] = { collection = item.collection, record = record }
        end

        return self:CommitEditorRecords(client, "Align editor selection", updates, action, values)
    end

    if ( action == "group" or action == "layer" ) then
        if ( action == "group" and values.ungroup != nil and !isbool(values.ungroup) ) then
            return false, "@builder.server.invalid_ungroup"
        end

        local bUngroup = action == "group" and values.ungroup == true
        if ( bUngroup and (values.id != nil or values.name != nil) ) then
            return false, "@builder.server.ungroup_no_destination"
        end

        local groupID

        if ( action == "group" and !bUngroup ) then
            groupID = values.id or self:NewID()
        end

        if ( action == "group" and !bUngroup and !values.id and !self:ValidateName(values.name) ) then
            return false, "@builder.server.group_give_name"
        end

        if ( action == "group" and values.id and !self.layout.groups[values.id] ) then
            return false, "@builder.server.group_missing"
        end

        if ( action == "layer" and !self:GetLayer(values.id) ) then
            return false, "@builder.server.event_layer_missing"
        end

        if ( action == "group" ) then
            local groups = {}
            if ( groupID ) then
                groups[groupID] = true
            end

            for _, item in ipairs(selected) do
                if ( item.record.group ) then
                    groups[item.record.group] = true
                end
            end

            for _, bucket in ipairs({ self.layout.placements, self.layout.zones }) do
                for _, member in pairs(bucket) do
                    if ( !member.group or !groups[member.group] ) then
                        continue
                    end

                    local bAllowed, errorText = self:CanEditRecord(client, member)
                    if ( !bAllowed ) then
                        return false, errorText
                    end

                    bAllowed, errorText = self:ValidateEditorOperation(member, client, action, values)
                    if ( !bAllowed ) then
                        return false, errorText
                    end
                end
            end
        end

        local affected = {}
        for _, item in ipairs(selected) do
            affected[#affected + 1] = item
        end

        if ( action == "layer" ) then
            local seen = {}
            for _, item in ipairs(selected) do
                if ( item.collection != "zones" or !item.record.logicalID ) then
                    continue
                end

                for id, sibling in pairs(self.layout.zones) do
                    if ( sibling.logicalID != item.record.logicalID or seen[id] ) then
                        continue
                    end

                    local bAllowed, errorText = self:CanEditRecord(client, sibling)
                    if ( !bAllowed ) then
                        return false, errorText
                    end

                    seen[id] = true
                    affected[#affected + 1] = { collection = "zones", record = sibling }
                end
            end
        end

        local updates = {}
        for _, item in ipairs(affected) do
            local record = table.Copy(item.record)
            if ( action == "group" ) then
                record.group = groupID
            else
                record.layer = values.id
            end

            local bAllowed, errorText = self:ValidateEditorOperation(record, client, action, values, item.record)
            if ( !bAllowed ) then
                return false, errorText
            end

            updates[#updates + 1] = { collection = item.collection, record = record }
        end

        local label = action == "group" and (bUngroup and "Ungroup editor selection" or "Group editor selection") or "Assign editor event layer"
        return self:Commit(client, label, function(layout)
            if ( action == "group" and !bUngroup and !values.id ) then
                layout.groups[groupID] = { id = groupID, name = self:ValidateName(values.name), owner = client:SteamID64() }
            end

            for _, item in ipairs(updates) do
                layout[item.collection][item.record.id] = item.record
            end
        end, { editorAction = action })
    end

    if ( action == "delete" and !bPlacements ) then
        local bDeleted, deleteReason = self:Commit(client, "Delete zone geometry", function(layout)
            for _, item in ipairs(selected) do
                layout.zones[item.record.id] = nil
            end
        end, { editorAction = action })

        if ( bDeleted ) then
            hook.Run("OnBuilderObjectsDeleted", client, selected)
        end

        return bDeleted, deleteReason
    end

    if ( action == "duplicate" and !bPlacements ) then
        local transformed, errorText = self:PrepareEditorTransform(selected, {
            pos = values.pos or Anchor(records[1]) + Vector(32, 0, 0),
            ang = values.ang or angle_zero,
            pivot = values.pivot or Anchor(records[1]),
            pivotAng = values.pivotAng or angle_zero,
        })

        if ( !transformed ) then
            return false, errorText
        end

        local logicalIDs, created = {}, {}
        for _, item in ipairs(transformed) do
            local record = item.record
            record.id = "zone." .. self:NewID()
            created[#created + 1] = { collection = "zones", id = record.id }

            if ( record.logicalID ) then
                logicalIDs[record.logicalID] = logicalIDs[record.logicalID] or "zone." .. self:NewID()
                record.logicalID = logicalIDs[record.logicalID]
            end

            record.owner = client:SteamID64()
            record.creatorName = client:Nick()
            record.layer = self:GetState(client).layer
            record.group = nil
            record._editToken = nil
            record._active = nil

            local bAllowed, validationReason = self:ValidateEditorOperation(record, client, action, values)
            if ( !bAllowed ) then
                return false, validationReason
            end
        end

        local bCommitted, commitReason = self:Commit(client, "Duplicate zone geometry", function(layout)
            for _, item in ipairs(transformed) do
                local record = item.record
                layout.zones[record.id] = record
            end
        end, { editorAction = action })

        return bCommitted, commitReason, created
    end

    return false, "@builder.server.operation_types_unsupported"
end
