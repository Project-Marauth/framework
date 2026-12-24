--- Authored-state adapters: for each scripted entity class, which of its fields and data tables the layout keeps, and how they come back on restore. Build Mode only knows the framework's own classes; addons and schemas describe theirs through `BUILDER:RegisterAdapter`.
---@realm server

local BUILDER = marauth.builder
BUILDER.adapters = BUILDER.adapters or {}
BUILDER.legacyClasses = BUILDER.legacyClasses or {}

local DUPLICATOR_FIELDS = {
    "Class", "Model", "Pos", "Angle", "PhysicsObjects", "Skin", "ModelScale", "ColGroup", "Mins", "Maxs",
    "Name", "WorkshopID", "FlexScale", "Flex", "BodyG", "_DuplicatedColor", "_DuplicatedMaterial",
    "_DuplicatedSubMaterials", "BoneManip", "EntityMods", "BoneMods",
}

--- Captures an initialized gathering node's remaining charges and replenishment deadline for immediate replacement.
---@param entity Entity
---@return table|nil
local function CaptureResourceGameplay(entity)
    local gathering = marauth.gathering
    local state = gathering and gathering.stock and gathering.stock[entity]
    if ( !istable(state) ) then
        return
    end

    return {
        resourceType = entity.resourceType or entity:GetSyncVar("gathering.type"),
        amount = state.amount,
        nextRefill = state.nextRefill,
    }
end

--- Restores depleted gathering stock only when an edited node still uses the same registered resource type.
---@param entity Entity
---@param gameplay table
---@param record table
local function RestoreResourceGameplay(entity, gameplay, record)
    local gathering = marauth.gathering
    local resourceType = IsValid(entity) and (entity.resourceType or entity:GetSyncVar("gathering.type"))
    local definition = gathering and gathering.types and gathering.types[resourceType]
    if ( !definition or !istable(gameplay) or gameplay.resourceType != resourceType or !isnumber(gameplay.amount) or gameplay.amount != gameplay.amount ) then
        return
    end

    local maximum = math.max(0, tonumber(definition.stock) or 0)
    local amount = math.Clamp(gameplay.amount, 0, maximum)
    local nextRefill = isnumber(gameplay.nextRefill) and gameplay.nextRefill == gameplay.nextRefill and math.max(0, gameplay.nextRefill) or 0

    gathering.stock = gathering.stock or {}
    gathering.stock[entity] = {
        amount = amount,
        nextRefill = amount < maximum and nextRefill or 0,
    }
end

--- Filters framework-owned entity data while preserving Sandbox appearance and tool modifiers.
---@param record table
---@param definition table
local function Sanitize(record, definition)
    if ( !istable(record.dupe) ) then return end

    local source = record.dupe
    local data = {}

    for _, field in ipairs(DUPLICATOR_FIELDS) do
        data[field] = source[field]
    end

    for _, field in ipairs(definition.fields or {}) do
        data[field] = source[field]
    end

    if ( definition.dataTables and istable(source.DT) ) then
        data.DT = {}

        for _, field in ipairs(definition.dataTables) do
            data.DT[field] = source.DT[field]
        end
    end

    if ( isfunction(definition.CopyData) ) then
        definition.CopyData(source, data)
    end

    record.dupe = data
end

--- Builds the adapter the session uses from a declarative definition.
---@param definition table
---@return table adapter
local function Build(definition)
    return {
        bPreservePhysics = definition.bPreservePhysics,
        CaptureGameplay = definition.CaptureGameplay,
        RestoreGameplay = definition.RestoreGameplay,
        Sanitize = function(record)
            Sanitize(record, definition)
        end,
        Capture = function(entity, record)
            for _, field in ipairs(definition.fields or {}) do
                record.dupe[field] = BUILDER:DecodeValue(BUILDER:EncodeValue(entity[field]))
            end

            if ( definition.dataTables ) then
                record.dupe.DT = record.dupe.DT or {}

                for _, field in ipairs(definition.dataTables) do
                    local getter = entity["Get" .. field]
                    if ( isfunction(getter) ) then record.dupe.DT[field] = getter(entity) end
                end
            end

            if ( isfunction(definition.CaptureData) ) then
                definition.CaptureData(entity, record)
            end

            Sanitize(record, definition)
        end,
        PreSpawn = function(entity, record)
            for _, field in ipairs(definition.fields or {}) do
                local value = record.dupe and record.dupe[field]
                if ( value == nil and record.config ) then value = record.config[field] end
                if ( value != nil ) then entity[field] = BUILDER:DecodeValue(BUILDER:EncodeValue(value)) end
            end
        end,
        Restore = function(entity, record)
            local data = record.dupe or {}

            for _, field in ipairs(definition.fields or {}) do
                if ( data[field] != nil ) then entity[field] = BUILDER:DecodeValue(BUILDER:EncodeValue(data[field])) end
            end

            if ( isfunction(definition.RestoreData) ) then
                definition.RestoreData(entity, data, record)
            end

            for _, field in ipairs(definition.dataTables or {}) do
                local value = data.DT and data.DT[field]
                local setterName = definition.setters and definition.setters[field] or "Set" .. field
                local setter = entity[setterName]
                if ( value != nil and isfunction(setter) ) then setter(entity, value) end
            end

            if ( isfunction(definition.PostRestore) ) then
                definition.PostRestore(entity, data, record)
            end
        end,
    }
end

--- Describes what the layout keeps of a scripted entity class and how it comes back; registering a class again replaces its adapter. `fields` are entity keys kept in `record.dupe` and set before spawn, `dataTables` are data table variables kept in `record.dupe.DT` (`setters` names any setter that is not `Set<Name>`), `legacyClasses` are older names a saved layout migrates to this class, `bPreservePhysics` keeps physics state, `CaptureGameplay(entity)` and `RestoreGameplay(entity, gameplay, record)` carry live state across a replacement, and `CaptureData(entity, record)`, `CopyData(source, data)`, `RestoreData(entity, data, record)` (before the setters) and `PostRestore(entity, data, record)` (after them) carry any other authored data.
---@realm server
---@param class string
---@param definition table
---@return table|nil adapter
function BUILDER:RegisterAdapter(class, definition)
    if ( !isstring(class) or class == "" or !istable(definition) ) then
        return
    end

    local adapter = Build(definition)
    self.adapters[class] = adapter

    for _, legacyClass in ipairs(definition.legacyClasses or {}) do
        self.legacyClasses[legacyClass] = class
    end

    return adapter
end

BUILDER.weaponAdapter = Build({})

BUILDER:RegisterAdapter("marauth_base_lootable", {})
BUILDER:RegisterAdapter("marauth_base_bench", {})

BUILDER:RegisterAdapter("marauth_npc", {
    CaptureData = function(entity, record)
        if ( record.config and isstring(record.config.name) and (record.name == record.class or record.name == entity.PrintName) ) then
            record.name = record.config.name
        end
    end,
})

BUILDER:RegisterAdapter("marauth_resource_node", {
    fields = { "resourceType" },
    CaptureGameplay = CaptureResourceGameplay,
    RestoreGameplay = RestoreResourceGameplay,
})

--- The adapter of a crafting station: its workbench type is kept, and published again when a station is edited in place. Classes derived from `marauth_crafting_station` register with it too.
---@realm server
BUILDER.craftingStationAdapter = {
    fields = { "stationID" },
    PostRestore = function(entity)
        if ( isstring(entity.stationID) ) then
            entity:SetSyncVar("crafting.stationID", entity.stationID)
        end
    end,
}

BUILDER:RegisterAdapter("marauth_crafting_station", BUILDER.craftingStationAdapter)
