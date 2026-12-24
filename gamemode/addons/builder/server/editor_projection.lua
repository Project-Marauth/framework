local BUILDER = marauth.builder
BUILDER.editorTokens = BUILDER.editorTokens or {}
BUILDER.editorModelBounds = BUILDER.editorModelBounds or {}
BUILDER.editorRecordModels = BUILDER.editorRecordModels or {}
BUILDER.editorRecordBounds = BUILDER.editorRecordBounds or {}

-- NikNaks has no autorun of its own: requiring it here is what sends it to clients, which the editor's map outlines need.
if ( !NikNaks and file.Exists("includes/modules/niknaks.lua", "LUA") ) then
    require("niknaks")
end

--- Invalidates only changed authored identities, including history replays and relationship edits.
---@param patch? table
---@return table|nil affected Placements whose relationship or group tokens changed.
function BUILDER:InvalidateEditorTokens(patch)
    if ( !patch ) then
        self.editorTokens = {}
        self.bEditorZonesInvalidated = false
        return
    end

    local affected = {}
    local groups = {}
    local layers = {}
    local logicalZones = {}
    local connections = {}
    local function Connect(first, second)
        if ( !isstring(first) or !isstring(second) ) then
            return
        end

        connections[first] = connections[first] or {}
        connections[second] = connections[second] or {}
        connections[first][second] = true
        connections[second][first] = true
    end

    for _, change in ipairs(patch) do
        local tokens = self.editorTokens[change.collection]
        if ( tokens ) then
            tokens[change.id] = nil
        end

        if ( change.collection == "placements" ) then
            affected[change.id] = true
            self.editorRecordModels[change.id] = nil
            self.editorRecordBounds[change.id] = nil
        elseif ( change.collection == "groups" ) then
            groups[change.id] = true
        elseif ( change.collection == "layers" ) then
            layers[change.id] = true
        end

        for _, record in ipairs({ change.before, change.after }) do
            if ( !istable(record) ) then
                continue
            end

            if ( change.collection == "constraints" ) then
                for _, endpoint in pairs(record.Entity or {}) do
                    if ( isstring(endpoint.Index) ) then
                        affected[endpoint.Index] = true
                    end
                end
            elseif ( change.collection == "placements" ) then
                if ( record.group ) then
                    groups[record.group] = true
                end

                if ( record.parent ) then
                    affected[record.parent] = true
                end
            elseif ( change.collection == "zones" ) then
                if ( record.logicalID ) then
                    logicalZones[record.logicalID] = true
                end

                if ( record.group ) then
                    groups[record.group] = true
                end
            end
        end
    end

    local groupAnchors = {}
    for id, record in pairs(self.layout and self.layout.placements or {}) do
        Connect(id, record.parent)

        if ( record.group ) then
            Connect(id, groupAnchors[record.group])
            groupAnchors[record.group] = id
        end

        if ( groups[record.group] or layers[record.layer or "base"] ) then
            affected[id] = true
        end
    end

    for _, record in pairs(self.layout and self.layout.constraints or {}) do
        local first

        for _, endpoint in pairs(record.Entity or {}) do
            if ( isstring(endpoint.Index) ) then
                Connect(first, endpoint.Index)
                first = first or endpoint.Index
            end
        end
    end

    local queue = table.GetKeys(affected)
    local index = 1
    while ( index <= #queue ) do
        local id = queue[index]
        for neighbour in pairs(connections[id] or {}) do
            if ( !affected[neighbour] ) then
                affected[neighbour] = true
                queue[#queue + 1] = neighbour
            end
        end

        index = index + 1
    end

    local placementTokens = self.editorTokens.placements or {}
    for id in pairs(affected) do
        placementTokens[id] = nil
    end

    for id, record in pairs(self.layout and self.layout.zones or {}) do
        if ( (logicalZones[record.logicalID] or groups[record.group] or layers[record.layer or "base"]) and marauth.zone and marauth.zone.editVersions ) then
            marauth.zone.editVersions[id] = nil
            self.bEditorZonesInvalidated = true
        end
    end

    return affected
end

--- Resolves a transient concurrency token independent of live movement and gameplay state.
---@param collection string
---@param id string
---@return string|nil
function BUILDER:GetEditorToken(collection, id)
    local record = self.layout and self.layout[collection] and self.layout[collection][id]
    if ( !record ) then
        return
    end

    if ( collection == "zones" ) then
        local zone = marauth.zone and marauth.zone.stored[id]
        return zone and zone._editToken
    end

    self.editorTokens[collection] = self.editorTokens[collection] or {}
    local tokens = self.editorTokens[collection]
    tokens[id] = tokens[id] or self:NewID()

    return tokens[id]
end

--- Tests usable local geometry without accepting malformed addon bounds.
---@param builder table
---@param mins any
---@param maxs any
---@return boolean
local function HasBounds(builder, mins, maxs)
    return isvector(mins) and isvector(maxs) and builder:IsFiniteTransform(mins) and builder:IsFiniteTransform(maxs)
        and mins.x <= maxs.x and mins.y <= maxs.y and mins.z <= maxs.z and mins:DistToSqr(maxs) >= 1
end

--- Resolves a positive scale without allowing invalid legacy values into projected coordinates.
---@param value any
---@return number
local function ReadScale(value)
    local scale = tonumber(value)

    if ( !scale or scale != scale or scale <= 0 or scale == math.huge ) then
        return 1
    end

    return math.Clamp(scale, 0.01, 100)
end

--- Returns a live entity only when both the placement identity and entity class still match.
---@param builder table
---@param record table
---@return Entity|nil
local function GetBoundEntity(builder, record)
    local entity = builder.entities and builder.entities[record.id]

    if ( IsValid(entity) and entity.marauthBuilderID == record.id and isfunction(entity.GetClass) and entity:GetClass() == record.class ) then
        return entity
    end
end

--- Resolves an NPC's authored model and scale through its existing template and type defaults.
---@param builder table
---@param record table
---@return table|nil
local function GetNPCConfiguration(builder, record)
    if ( record.kind != "npc" and record.class != "marauth_npc" or !marauth.npc ) then
        return
    end

    local config = record.config or {}
    local definition = isfunction(marauth.npc.GetDefinition) and marauth.npc:GetDefinition(record.defKey or config.defKey)
    local resolved = builder:DecodeValue(builder:EncodeValue(definition or {}))

    for key, value in pairs(config) do
        resolved[key] = builder:DecodeValue(builder:EncodeValue(value))
    end

    return resolved
end

--- Accepts a configured model path while allowing empty legacy fields to fall through.
---@param value any
---@return string|nil
local function ReadModel(value)
    return isstring(value) and value != "" and value or nil
end

--- Resolves authored models before using a placement-bound entity's class-selected default model.
---@param builder table
---@param record table
---@param entity? Entity
---@param npcConfig? table
---@return string|nil
local function ResolveModel(builder, record, entity, npcConfig)
    local model = ReadModel(npcConfig and npcConfig.model) or ReadModel(record.model) or ReadModel(record.config and record.config.model) or ReadModel(record.dupe and record.dupe.Model)

    if ( isstring(model) and model != "" ) then
        return model
    end

    if ( npcConfig and isfunction(marauth.npc.GetDisplayModel) ) then
        local bSuccess, npcModel = pcall(marauth.npc.GetDisplayModel, marauth.npc, npcConfig)

        if ( bSuccess and isstring(npcModel) and npcModel != "" ) then
            return npcModel
        end
    end

    local stored = isstring(record.class) and scripted_ents.GetStored(record.class)
    local definition = stored and stored.t
    model = definition and (ReadModel(definition.DefaultModel) or ReadModel(definition.Model))

    if ( isstring(model) and model != "" ) then
        return model
    end

    local cached = builder.editorRecordModels[record.id]

    if ( cached and cached.class == record.class ) then
        return cached.model
    end

    if ( entity and isfunction(entity.GetModel) ) then
        model = entity:GetModel()

        if ( isstring(model) and model != "" ) then
            builder.editorRecordModels[record.id] = { class = record.class, model = model }
            return model
        end
    end
end

--- Returns genuine local geometry with authored scale, independent of gameplay position or angles.
---@param record table
---@return Vector
---@return Vector
---@return string|nil model
function BUILDER:GetEditorBounds(record)
    local geometry = self:GetPreviewGeometry(record)
    if ( geometry and isvector(geometry.mins) and isvector(geometry.maxs) ) then
        return geometry.mins, geometry.maxs, record.model
    end

    local data = record.dupe
    local entity = GetBoundEntity(self, record)
    local npcConfig = GetNPCConfiguration(self, record)
    local model = ResolveModel(self, record, entity, npcConfig)
    local appearanceScale = record.appearance and record.appearance.scale
    local scale = ReadScale(appearanceScale or npcConfig and npcConfig.scale or record.config and record.config.scale or data and data.ModelScale)

    if ( model ) then
        local bounds = self.editorModelBounds[model]

        if ( !bounds or !HasBounds(self, bounds[1], bounds[2]) ) then
            bounds = nil

            if ( isfunction(util.GetModelInfo) ) then
                local bSuccess, modelInfo = pcall(util.GetModelInfo, model)

                if ( bSuccess and istable(modelInfo) and HasBounds(self, modelInfo.HullMin, modelInfo.HullMax) ) then
                    bounds = { modelInfo.HullMin, modelInfo.HullMax }
                end
            end

            if ( !bounds and entity and isfunction(entity.GetModelBounds) and isfunction(entity.GetModel) and entity:GetModel() == model ) then
                local bSuccess, modelMins, modelMaxs = pcall(entity.GetModelBounds, entity)

                if ( bSuccess and HasBounds(self, modelMins, modelMaxs) ) then
                    bounds = { modelMins, modelMaxs }
                end
            end

            self.editorModelBounds[model] = bounds
        end

        if ( bounds ) then
            return bounds[1] * scale, bounds[2] * scale, model
        end
    end

    if ( istable(data) and HasBounds(self, data.Mins, data.Maxs) ) then
        local ratio = scale / ReadScale(data.ModelScale)
        return data.Mins * ratio, data.Maxs * ratio, model
    end

    if ( entity and isfunction(entity.OBBMins) and isfunction(entity.OBBMaxs) ) then
        local bSuccess, mins, maxs = pcall(function()
            return entity:OBBMins(), entity:OBBMaxs()
        end)

        if ( bSuccess and HasBounds(self, mins, maxs) ) then
            local liveScale = isfunction(entity.GetModelScale) and ReadScale(entity:GetModelScale()) or 1
            local bounds = { class = record.class, mins = mins * (1 / liveScale), maxs = maxs * (1 / liveScale) }
            self.editorRecordBounds[record.id] = bounds
            return bounds.mins * scale, bounds.maxs * scale, model
        end
    end

    local cached = self.editorRecordBounds[record.id]

    if ( cached and cached.class == record.class and HasBounds(self, cached.mins, cached.maxs) ) then
        return cached.mins * scale, cached.maxs * scale, model
    end

    return Vector(-16, -16, -16), Vector(16, 16, 16), model
end
