local BUILDER = marauth.builder

BUILDER.editorTypes = BUILDER.editorTypes or {}
BUILDER.zoneFields = BUILDER.zoneFields or {}
BUILDER.zoneTemplates = BUILDER.zoneTemplates or {}
BUILDER.environmentFields = BUILDER.environmentFields or {}

local ENVIRONMENT_SYNC_VAR = "builder.environment"
local NO_ENVIRONMENT = {}
BUILDER.zoneActions = BUILDER.zoneActions or {}

local EDITOR_OPERATIONS = {
    create = true,
    update = true,
    transform = true,
    move = true,
    rotate = true,
    resize = true,
    duplicate = true,
    delete = true,
    group = true,
    layer = true,
    align = true,
    prefab_save = true,
}

local PHYSICS_PROP_CLASSES = {
    prop_physics = true,
    prop_physics_multiplayer = true,
}

local PLACEMENT_FIELDS = {
    { id = "name", label = "@builder.shared.field.name", type = "string", maximum = 96 },
    { id = "model", label = "@builder.shared.field.model", type = "string", maximum = 256 },
    { id = "pos", label = "@builder.shared.field.position", type = "vector" },
    { id = "ang", label = "@builder.shared.field.rotation", type = "angle" },
    { id = "frozen", label = "@builder.shared.field.frozen", type = "boolean", default = true },
    {
        id = "skin",
        label = "@builder.shared.field.skin",
        type = "number",
        path = "appearance.skin",
        minimum = 0,
        maximum = 255,
        integer = true,
        default = 0
    },
    {
        id = "color",
        label = "@builder.shared.field.color",
        type = "color",
        path = "appearance.color",
        default = Color(255, 255, 255)
    },
    {
        id = "material",
        label = "@builder.shared.field.material",
        type = "string",
        path = "appearance.material",
        maximum = 256,
        default = ""
    },
    {
        id = "modelScale",
        label = "@builder.shared.field.model_scale",
        type = "number",
        path = "appearance.scale",
        minimum = 0.05,
        maximum = 16,
        default = 1
    },
    {
        id = "bodygroups",
        label = "@builder.shared.field.bodygroups",
        type = "typed_map",
        path = "appearance.bodygroups",
        valueType = "number",
        numericKeys = true
    },
    {
        id = "submaterials",
        label = "@builder.shared.field.submaterials",
        type = "typed_map",
        path = "appearance.submaterials",
        valueType = "string",
        numericKeys = true
    },
}

local ZONE_FIELDS = {
    { id = "name", label = "@builder.shared.field.name", type = "string", maximum = 96 },
    {
        id = "priority",
        label = "@builder.shared.field.priority",
        type = "number",
        minimum = -999999,
        maximum = 999999,
        default = 0
    },
    { id = "enabled", label = "@builder.shared.field.enabled", type = "boolean", default = true },
    { id = "flags", label = "@builder.shared.field.typed_flags", type = "typed_map" },
    { id = "data", label = "@builder.shared.field.typed_data", type = "typed_map" },
    {
        id = "categories",
        label = "@builder.shared.field.categories",
        type = "string",
        path = "data.category",
        list = true,
        maximum = 512
    },
    {
        id = "safezone",
        label = "@builder.shared.field.safe_zone",
        type = "boolean",
        path = "flags.safezone",
        default = false
    },
    { id = "radiation", label = "@builder.shared.field.radiation", type = "boolean", effect = "radiation" },
    {
        id = "radiationDamage",
        label = "@builder.shared.field.radiation_damage",
        type = "number",
        path = "data.radiation.damage",
        minimum = 0,
        maximum = 1000,
        default = 1
    },
    { id = "restricted", label = "@builder.shared.field.restricted_zone", type = "boolean", effect = "restricted" },
    {
        id = "restrictedFactions",
        label = "@builder.shared.field.allowed_factions",
        type = "string",
        path = "data.restricted.factions",
        list = true,
        registry = "faction",
        maximum = 512
    },
    { id = "ambience", label = "@builder.shared.field.ambience_override", type = "boolean", effect = "ambience" },
    {
        id = "ambienceStyle",
        label = "@builder.shared.field.ambience_style",
        type = "string",
        path = "data.ambience.style",
        maximum = 96,
        default = ""
    },
    {
        id = "ambienceStage",
        label = "@builder.shared.field.ambience_stage",
        type = "string",
        path = "data.ambience.stage",
        maximum = 96,
        default = ""
    },
    { id = "falldamage", label = "@builder.shared.field.falldamage_override", type = "boolean", effect = "falldamage" },
    {
        id = "falldamageScale",
        label = "@builder.shared.field.falldamage_scale",
        type = "number",
        path = "data.falldamage.scale",
        minimum = 0,
        maximum = 100,
        default = 1
    },
}

--- Registers typed fields, operation capabilities, server catalogue entries and proposed-record validation independently of persistence adapters. A type whose fields do not map onto one record path marks them `bVirtual` and supplies `GetValues(record, values)` to fill them for the inspector and `ApplyValues(record, result, values)` to write them into the edited copy, returning a reason to refuse.
---@param id string
---@param definition table
function BUILDER:RegisterEditorType(id, definition)
    if ( !isstring(id) or !string.match(id, "^[%w_]+$") or !istable(definition) ) then
        return false
    end

    if ( definition.fields and !istable(definition.fields) or definition.classes and !istable(definition.classes) or definition.operations and !istable(definition.operations) or definition.Match and !isfunction(definition.Match) or definition.Validate and !isfunction(definition.Validate) or definition.GetPreviewGeometry and !isfunction(definition.GetPreviewGeometry) or definition.ResizeBox and !isfunction(definition.ResizeBox) or definition.GetValues and !isfunction(definition.GetValues) or definition.ApplyValues and !isfunction(definition.ApplyValues) or definition.catalogue and !istable(definition.catalogue) and !isfunction(definition.catalogue) ) then
        return false
    end

    definition.id = id
    definition.label = definition.label or id
    self.editorTypes[id] = definition
    self.editorCatalogue = nil
    self.editorCatalogueByID = nil

    if ( self.editor ) then
        self.editor.previewGeometryCache = nil
    end

    return true
end

--- Adds a typed inspector field to every zone type, so a schema can classify zones without editing the builder. Registering an id again replaces that field in place, which keeps a hot reload idempotent.
---@param field table Field definition in the shape `RegisterEditorType` takes.
---@return boolean bRegistered
function BUILDER:RegisterZoneField(field)
    if ( !istable(field) or !isstring(field.id) or !isstring(field.type) ) then
        return false
    end

    for index, existing in ipairs(self.zoneFields) do
        if ( existing.id == field.id ) then
            self.zoneFields[index] = field
            return true
        end
    end

    self.zoneFields[#self.zoneFields + 1] = field

    return true
end

--- Adds a typed property to the map's environment properties, shown on the editor's Map page. Registering an id again replaces that field in place.
---@param field table Field definition in the shape `RegisterEditorType` takes.
---@return boolean bRegistered
function BUILDER:RegisterEnvironmentField(field)
    if ( !istable(field) or !isstring(field.id) or !isstring(field.type) ) then
        return false
    end

    for index, existing in ipairs(self.environmentFields) do
        if ( existing.id == field.id ) then
            self.environmentFields[index] = field
            return true
        end
    end

    self.environmentFields[#self.environmentFields + 1] = field

    return true
end

--- Returns the map's environment properties. Every player has these, unlike the rest of the layout, which only reaches builders.
---@return table
function BUILDER:GetEnvironment()
    if ( CLIENT ) then
        return game.GetWorld():GetSyncVar(ENVIRONMENT_SYNC_VAR, NO_ENVIRONMENT)
    end

    local record = self.layout and self.layout.environment and self.layout.environment.map

    return record and record.values or NO_ENVIRONMENT
end

--- Returns one environment property, or `fallback` when it has not been set.
---@param id string
---@param fallback? any
---@return any
function BUILDER:GetEnvironmentValue(id, fallback)
    local value = self:GetEnvironment()[id]

    if ( value == nil ) then
        return fallback
    end

    return value
end

if ( SERVER ) then
    --- Replicates the environment properties to every client, including anyone who joins later.
    function BUILDER:PublishEnvironment()
        game.GetWorld():SetSyncVar(ENVIRONMENT_SYNC_VAR, self:GetEnvironment())
    end
end

--- Offers a pre-filled zone in the editor's catalogue, placed like any other zone but with some of its registered fields already set.
---@param id string Stable identifier, unique among templates.
---@param template table `name`, optional geometry `type` ("box" by default), and `defaults` mapping zone field ids to their initial values.
---@return boolean bRegistered
function BUILDER:RegisterZoneTemplate(id, template)
    if ( !isstring(id) or !string.match(id, "^[%w_]+$") or !istable(template) or !isstring(template.name) ) then
        return false
    end

    self.zoneTemplates[id] = template
    self.editorCatalogue = nil
    self.editorCatalogueByID = nil

    return true
end

--- Adds a button to the inspector while a zone it applies to is selected. Client only, because the callbacks run in the editor.
---@param id string Stable identifier, unique among actions.
---@param action table `label`, optional `hint`, optional `IsVisible(record)` and `OnRun(record)`.
---@return boolean bRegistered
function BUILDER:RegisterZoneAction(id, action)
    if ( !isstring(id) or !istable(action) or !isstring(action.label) or !isfunction(action.OnRun) ) then
        return false
    end

    self.zoneActions[id] = action

    return true
end

--- Resolves the registered inspector type without reading mutable gameplay state.
---@param record table
---@return string
function BUILDER:ResolveEditorType(record)
    if ( !istable(record) ) then
        return "entity"
    end

    if ( record.type and record.flags ) then
        return "zone_" .. record.type
    end

    if ( record.kind == "npc" or record.class == "marauth_npc" ) then
        return "npc"
    end

    if ( record.kind == "spawn" ) then
        return "spawn"
    end

    if ( record.lootType or record.kind == "lootable" or record.class == "marauth_base_lootable" ) then
        return "lootable"
    end

    local chosen, priority = "entity", -math.huge
    for id, definition in pairs(self.editorTypes) do
        local bMatches = definition.classes and definition.classes[record.class] or definition.kind and definition.kind == record.kind
        if ( definition.Match ) then
            bMatches = definition.Match(record)
        end

        if ( bMatches and (definition.priority or 0) > priority ) then
            chosen = id
            priority = definition.priority or 0
        end
    end

    return chosen
end

--- Resolves optional composite authored geometry without exposing editor callbacks over the network.
---@param record table
---@return table|nil geometry Local parts with optional bonePositions and bHidden, corners, bounds, validity, reason and bDrawBarrier.
function BUILDER:GetPreviewGeometry(record)
    local definition = self.editorTypes and self.editorTypes[self:ResolveEditorType(record)]
    if ( !definition or !isfunction(definition.GetPreviewGeometry) ) then
        return
    end

    return definition.GetPreviewGeometry(record)
end

--- Returns the callback that writes a resized box onto a record, for types whose bounds are an authored box rather than a model's. The resize tool then drags the box's faces in the record's own orientation instead of scaling it.
---@param record table
---@return function|nil resize `(record, mins, maxs)`, writing the box and returning the field values to save.
function BUILDER:GetBoxResizer(record)
    local definition = self.editorTypes[self:ResolveEditorType(record)]
    return definition and definition.ResizeBox
end

--- Returns normalized capabilities for a registered authored type without exposing its callbacks.
---@param record table
---@return table
function BUILDER:GetEditorOperations(record)
    local typeID = self:ResolveEditorType(record)
    local definition = self.editorTypes[typeID] or self.editorTypes.entity
    local operations = table.Copy(EDITOR_OPERATIONS)

    for name in pairs(operations) do
        if ( definition and definition.operations and definition.operations[name] == false ) then
            operations[name] = false
        end
    end

    if ( string.StartWith(typeID, "zone_") ) then
        operations.prefab_save = false
    end

    if ( typeID == "zone_box" ) then
        operations.rotate = false
    end

    if ( typeID == "spawn" ) then
        operations.resize = false
    end

    if ( !operations.transform ) then
        operations.move = false
        operations.rotate = false
        operations.resize = false
    end

    if ( !operations.move ) then
        operations.align = false
    end

    return operations
end

--- Builds bounded registry choices without exposing callbacks or gameplay contents.
---@param name string
---@param record table
---@return table
function BUILDER:GetEditorChoices(name, record)
    local choices = {}
    local registry

    if ( name == "loot" ) then
        registry = marauth.lootable and marauth.lootable.types
    end

    if ( name == "faction" ) then
        registry = marauth.faction and marauth.faction.stored
    end

    if ( name == "class" ) then
        registry = marauth.class and marauth.class.stored
    end

    if ( name == "resource" ) then
        registry = marauth.gathering and marauth.gathering.types
    end

    if ( name == "station" ) then
        registry = marauth.crafting and marauth.crafting.workbenches
    end

    if ( name == "npc" ) then
        registry = marauth.npc and marauth.npc.definitions
    end

    if ( name == "role" ) then
        return self:GetEditorChoices(record.config and record.config.roleKind or "faction", record)
    end

    for key, definition in pairs(registry or {}) do
        if ( !istable(definition) ) then
            continue
        end

        local value = definition.uniqueID or definition.id or key
        if ( !isstring(value) and !isnumber(value) ) then
            continue
        end

        choices[#choices + 1] = { value = value, label = tostring(definition.name or definition.label or value) }
    end

    table.sort(choices, function(left, right)
        return marauth.language:Translate(left.label) < marauth.language:Translate(right.label)
    end)

    return choices
end

--- Returns explicit typed fields for the selected authored record.
---@param record table
---@return table
function BUILDER:GetEditorFields(record)
    local typeID = self:ResolveEditorType(record)
    local definition = self.editorTypes[typeID] or self.editorTypes.entity
    local fields = {}
    local base = string.StartWith(typeID, "zone_") and ZONE_FIELDS or PLACEMENT_FIELDS
    if ( typeID == "spawn" or definition and definition.bTransformOnly ) then
        base = { PLACEMENT_FIELDS[1], PLACEMENT_FIELDS[3], PLACEMENT_FIELDS[4] }
    end

    for _, field in ipairs(base) do
        fields[#fields + 1] = table.Copy(field)
    end

    if ( string.StartWith(typeID, "zone_") ) then
        for _, field in ipairs(self.zoneFields) do
            fields[#fields + 1] = table.Copy(field)
        end
    end

    for _, field in ipairs(definition and definition.fields or {}) do
        if ( field.id == "npcFaction" and (!record.config or record.config.type != "class_picker") ) then
            continue
        end

        if ( field.classes and !field.classes[record.class] ) then
            continue
        end

        fields[#fields + 1] = table.Copy(field)
    end

    local operations = self:GetEditorOperations(record)
    for _, field in ipairs(fields) do
        if ( field.type == "choice" and field.registry ) then
            field.choices = self:GetEditorChoices(field.registry, record)
        end

        field.category = field.category or (string.StartWith(typeID, "zone_") and "@builder.shared.category.zone" or "@builder.shared.category.object")

        if ( !operations.update or !operations.move and (field.id == "pos" or field.id == "center" or field.id == "origin") or !operations.rotate and field.id == "ang" or !operations.resize and (field.id == "mins" or field.id == "maxs" or field.id == "radius" or field.id == "modelScale") ) then
            field.operationReadOnly = true
        end
    end

    return fields
end

BUILDER:RegisterEditorType("entity", { label = "@builder.shared.type.entity" })
BUILDER:RegisterEditorType("prop", {
    label = "@builder.shared.type.prop",
    classes = {
        prop_physics = true,
        prop_dynamic = true,
        prop_dynamic_override = true,
        prop_ragdoll = true,
        prop_effect = true
    },
    fields = {
        {
            id = "propUnbreakable",
            label = "@builder.shared.field.unbreakable",
            type = "boolean",
            path = "config.bUnbreakable",
            category = "@builder.shared.category.damage",
            classes = PHYSICS_PROP_CLASSES,
            default = false
        },
        {
            id = "propHealth",
            label = "@builder.shared.field.health",
            type = "number",
            path = "config.health",
            category = "@builder.shared.category.damage",
            classes = PHYSICS_PROP_CLASSES,
            minimum = 0,
            maximum = 100000,
            integer = true,
            default = 0
        },
        {
            id = "propRespawnTime",
            label = "@builder.shared.field.respawn_time",
            type = "number",
            path = "config.respawnTime",
            category = "@builder.shared.category.damage",
            classes = PHYSICS_PROP_CLASSES,
            minimum = 0,
            maximum = 86400,
            integer = true,
            default = 0
        },
    },
})
BUILDER:RegisterEditorType("npc", {
    label = "@builder.shared.type.npc",
    fields = {
        {
            id = "npcDefinition",
            label = "@builder.shared.field.template",
            type = "string",
            path = "config.defKey",
            readOnly = true
        },
        { id = "npcType", label = "@builder.shared.field.behavior", type = "string", path = "config.type", readOnly = true },
        {
            id = "npcName",
            label = "@builder.shared.field.display_name",
            type = "string",
            path = "config.name",
            maximum = 96,
            default = ""
        },
        {
            id = "npcDescription",
            label = "@builder.shared.field.description",
            type = "string",
            path = "config.description",
            maximum = 512,
            default = ""
        },
        {
            id = "npcPhrase",
            label = "@builder.shared.field.use_prompt",
            type = "string",
            path = "config.phrase",
            maximum = 256,
            default = ""
        },
        {
            id = "npcFaction",
            label = "@builder.shared.field.faction",
            type = "choice",
            path = "config.data.faction",
            registry = "faction"
        },
        {
            id = "npcLocked",
            label = "@builder.shared.field.locked",
            type = "boolean",
            path = "config.bLocked",
            category = "@builder.shared.category.access",
            default = false
        },
        {
            id = "npcLockedReason",
            label = "@builder.shared.field.locked_message",
            type = "string",
            path = "config.lockedReason",
            category = "@builder.shared.category.access",
            maximum = 256,
            default = ""
        },
    },
})
BUILDER:RegisterEditorType("lootable", {
    label = "@builder.shared.type.lootable",
    fields = {
        { id = "lootType", label = "@builder.shared.field.loot_profile", type = "choice", registry = "loot" },
        {
            id = "lootName",
            label = "@builder.shared.field.container_name",
            type = "string",
            path = "lootOverrides.name",
            maximum = 96,
            default = ""
        },
        {
            id = "lootLocked",
            label = "@builder.shared.field.initially_locked",
            type = "boolean",
            path = "lootOverrides.bLocked",
            default = false
        },
        {
            id = "lootSearchTime",
            label = "@builder.shared.field.search_time",
            type = "number",
            path = "lootOverrides.searchTime",
            minimum = 0,
            maximum = 3600,
            default = 3
        },
        {
            id = "lootForceOpenTime",
            label = "@builder.shared.field.force_open_time",
            type = "number",
            path = "lootOverrides.forceOpenTime",
            minimum = 0,
            maximum = 3600,
            default = 8
        },
        {
            id = "lootRefillTime",
            label = "@builder.shared.field.refill_time",
            type = "number",
            path = "lootOverrides.refillTime",
            minimum = 0,
            maximum = 2592000,
            default = 300
        },
        {
            id = "lootMaxItems",
            label = "@builder.shared.field.maximum_items",
            type = "number",
            path = "lootOverrides.maxItems",
            minimum = 0,
            maximum = 256,
            integer = true,
            default = 6
        },
    },
})
BUILDER:RegisterEditorType("spawn", {
    label = "@builder.shared.type.spawn",
    fields = {
        {
            id = "spawnRoleKind",
            label = "@builder.shared.field.role_type",
            type = "choice",
            path = "config.roleKind",
            choices = { { value = "faction", label = "@builder.shared.role_kind.faction" }, { value = "class", label = "@builder.shared.role_kind.class" } }
        },
        { id = "spawnRoleID", label = "@builder.shared.field.role", type = "choice", path = "config.roleID", registry = "role" },
        { id = "spawnLabel", label = "@builder.shared.field.spawn_area", type = "string", path = "config.label", maximum = 96 },
    },
})

BUILDER:RegisterEditorType("crafting", {
    label = "@builder.shared.type.crafting",
    priority = 10,
    Match = function(record)
        if ( record.dupe and record.dupe.stationID != nil ) then
            return true
        end

        local stored = isstring(record.class) and scripted_ents.Get(record.class)

        return istable(stored) and isstring(stored.stationID)
    end,
    fields = {
        {
            id = "stationID",
            label = "@builder.shared.field.workbench_type",
            type = "choice",
            path = "dupe.stationID",
            registry = "station"
        }
    },
})

BUILDER:RegisterEditorType("resource", {
    label = "@builder.shared.type.resource",
    classes = { marauth_resource_node = true },
    fields = {
        {
            id = "resourceType",
            label = "@builder.shared.field.resource",
            type = "choice",
            path = "config.resourceType",
            registry = "resource"
        }
    },
})
BUILDER:RegisterEnvironmentField({ id = "displayName", label = "@builder.shared.field.map_name", type = "string", maximum = 96 })

BUILDER:RegisterEditorType("zone_box", {
    label = "@builder.shared.type.zone_box",
    fields = {
        { id = "mins", label = "@builder.shared.field.minimum", type = "vector" },
        { id = "maxs", label = "@builder.shared.field.maximum", type = "vector" }
    }
})
BUILDER:RegisterEditorType("zone_sphere", {
    label = "@builder.shared.type.zone_sphere",
    fields = {
        { id = "center", label = "@builder.shared.field.center", type = "vector" },
        { id = "radius", label = "@builder.shared.field.radius", type = "number", minimum = 0.01, maximum = 131072 }
    }
})
BUILDER:RegisterEditorType("zone_pvs", {
    label = "@builder.shared.type.zone_pvs",
    fields = {
        { id = "origin", label = "@builder.shared.field.origin", type = "vector" },
        { id = "radius", label = "@builder.shared.field.radius", type = "number", minimum = 0, maximum = 131072 }
    }
})
BUILDER:RegisterEditorType("zone_trace", {
    label = "@builder.shared.type.zone_trace",
    fields = {
        { id = "origin", label = "@builder.shared.field.origin", type = "vector" },
        { id = "radius", label = "@builder.shared.field.radius", type = "number", minimum = 0, maximum = 131072 }
    }
})
