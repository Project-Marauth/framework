local BUILDER = marauth.builder

local MAX_PAGE_BYTES = 7168
local MAX_OPERATION_BITS = 32768 * 8
local MODEL_LIMIT = 16384
local CATEGORIES = {
    all = true,
    props = true,
    entities = true,
    npcs = true,
    lootables = true,
    zones = true,
    spawns = true,
    prefabs = true
}

--- Validates short client request identifiers used to correlate demand-driven responses.
local function IsRequestID(value)
    return isstring(value) and #value > 0 and #value <= 64 or isnumber(value) and value == math.floor(value) and value >= 0 and value <= 2147483647
end

--- Returns whether a catalogue category is available to this builder.
local function CanUseCategory(client, category)
    if ( category == "zones" ) then
        return client:HasPrivilege(MARAUTH_PRIV_EDIT_ZONES)
    end

    if ( category == "spawns" ) then
        return client:HasPrivilege(MARAUTH_PRIV_EDIT_SPAWNS)
    end

    if ( category == "npcs" ) then
        return client:HasPrivilege(MARAUTH_PRIV_EDIT_NPCS)
    end

    return true
end

--- Collects spawn-list models without crawling the full mounted content tree, counting as it goes so a long list stays linear.
---@param source table
---@param models table
---@param depth number
---@param tally table
local function CollectModels(source, models, depth, tally)
    if ( !istable(source) or depth > 8 or tally.count >= MODEL_LIMIT ) then
        return
    end

    for key, value in pairs(source) do
        if ( isstring(value) and (key == "model" or key == "Model") and string.match(value, "^models/.+%.mdl$") ) then
            local lowered = string.lower(value)

            if ( !models[lowered] ) then
                models[lowered] = value
                tally.count = tally.count + 1
            end
        elseif ( istable(value) ) then
            CollectModels(value, models, depth + 1, tally)
        end
    end
end

--- Builds the installed authoring catalogue once without private inventories or callbacks. Models are deliberately not looked up here: every file lookup walks all the mounted content, which blocked the game for minutes on a listen server. A missing model is refused when it is placed instead.
---@return table
function BUILDER:BuildEditorCatalogue()
    local entries, models, seen, lookup = {}, {}, {}, {}
    local tally = { count = 0 }

    local function Add(entry)
        if ( !istable(entry) or !isstring(entry.id) or #entry.id > 512 or seen[entry.id] or !isstring(entry.name) or !isstring(entry.type) or !self.editorTypes[entry.type] or !CATEGORIES[entry.category] or entry.category == "all" ) then
            return
        end

        entry.name = string.sub(entry.name, 1, 96)

        if ( entry.model and !isstring(entry.model) ) then
            return
        end

        seen[entry.id] = true
        lookup[entry.id] = entry
        entries[#entries + 1] = {
            id = entry.id,
            type = entry.type,
            name = entry.name,
            category = entry.category,
            class = entry.class,
            model = entry.model,
            definition = entry.definition,
            adminOnly = entry.adminOnly,
            defaults = entry.defaults,
        }
    end

    Add({
        id = "prop:custom",
        type = "prop",
        name = "@builder.server.catalogue.prop_by_model_path",
        category = "props",
        class = "prop_physics"
    })

    for _, filename in ipairs(file.Find("settings/spawnlist/*.txt", "GAME") or {}) do
        local text = file.Read("settings/spawnlist/" .. filename, "GAME")
        if ( !isstring(text) or #text > 2097152 ) then
            continue
        end

        local bParsed, contents = pcall(util.KeyValuesToTable, text)
        if ( bParsed ) then
            CollectModels(contents, models, 0, tally)
        end
    end

    CollectModels(list.Get("SpawnableModels") or {}, models, 0, tally)

    for _, record in pairs(self.layout and self.layout.placements or {}) do
        if ( isstring(record.model) and self:ResolveEditorType(record) == "prop" ) then
            models[string.lower(record.model)] = record.model
        end
    end

    for _, model in pairs(models) do
        Add({
            id = "prop:" .. model,
            type = "prop",
            name = string.StripExtension(string.GetFileFromFilename(model)),
            category = "props",
            model = model,
            class = "prop_physics"
        })
    end

    for class, stored in pairs(scripted_ents.GetList()) do
        local definition = stored.t or stored
        if ( definition.Spawnable != true or definition.DoNotDuplicate or definition.DisableDuplicator or definition.marauthBuildHelper ) then
            continue
        end

        if ( string.StartWith(class, "marauth_npc_") ) then
            continue
        end

        local record = { class = class }
        local typeID = self:ResolveEditorType(record)
        Add({
            id = "entity:" .. class,
            type = typeID,
            name = definition.PrintName or class,
            category = "entities",
            class = class,
            model = isstring(definition.Model) and definition.Model or isstring(definition.model) and definition.model or nil,
            adminOnly = definition.AdminOnly == true
        })
    end

    for key, definition in pairs(marauth.npc and marauth.npc.definitions or {}) do
        local model = marauth.npc:GetDisplayModel(definition)
        Add({
            id = "npc:" .. key,
            type = "npc",
            name = marauth.npc:GetDisplayName(definition),
            category = "npcs",
            class = "marauth_npc",
            model = model,
            definition = key
        })
    end

    for key, definition in pairs(marauth.lootable and marauth.lootable.types or {}) do
        for i, model in ipairs(definition.models or {}) do
            Add({
                id = "loot:" .. key .. ":" .. i,
                type = "lootable",
                name = definition.name or key,
                category = "lootables",
                class = "marauth_base_lootable",
                model = model,
                definition = key
            })
        end

        Add({
            id = "loot:" .. key,
            type = "lootable",
            name = marauth.language:Pack("builder.server.catalogue.by_model_path", definition.name or key),
            category = "lootables",
            class = "marauth_base_lootable",
            definition = key
        })
    end

    for _, zoneType in ipairs({ "box", "sphere", "pvs", "trace" }) do
        if ( marauth.zone and marauth.zone:GetType(zoneType) ) then
            Add({
                id = "zone:" .. zoneType,
                type = "zone_" .. zoneType,
                name = self.editorTypes["zone_" .. zoneType].label,
                category = "zones"
            })
        end
    end

    for key, template in SortedPairs(self.zoneTemplates) do
        local zoneType = template.type or "box"
        if ( marauth.zone and marauth.zone:GetType(zoneType) ) then
            Add({
                id = "zone:template:" .. key,
                type = "zone_" .. zoneType,
                name = template.name,
                category = "zones",
                defaults = self:DecodeValue(self:EncodeValue(template.defaults or {})),
                editorDefaults = template.defaults,
            })
        end
    end

    for _, roleKind in ipairs({ "faction", "class" }) do
        local registry = marauth[roleKind]
        for key, role in pairs(registry and registry:GetAll() or {}) do
            local roleID = role.uniqueID or role.id or key
            Add({
                id = "spawn:" .. roleKind .. ":" .. tostring(roleID),
                type = "spawn",
                name = role.name or tostring(roleID),
                category = "spawns",
                class = "marauth_spawn_marker",
                definition = roleID,
                defaults = { roleKind = roleKind }
            })
        end
    end

    for key, definition in pairs(marauth.gathering and marauth.gathering.types or {}) do
        local model = definition.model
        Add({
            id = "resource:" .. key,
            type = "resource",
            name = definition.name or definition.label or key,
            category = "entities",
            class = "marauth_resource_node",
            model = isstring(model) and model or nil,
            definition = key
        })
    end

    for typeID, definition in pairs(self.editorTypes) do
        local catalogue = definition.catalogue
        if ( isfunction(catalogue) ) then
            local bCalled, result = pcall(catalogue, self)
            catalogue = bCalled and result or nil

            if ( !bCalled ) then
                marauth.util:PrintWarning("[Build Editor] Catalogue " .. typeID .. ": " .. tostring(result))
            end
        end

        if ( !istable(catalogue) ) then
            continue
        end

        for index, source in ipairs(catalogue) do
            if ( index > 4096 ) then
                break
            end

            if ( !istable(source) or !isstring(source.id) or !string.match(source.id, "^[%w_%.%-]+$") ) then
                continue
            end

            local record = istable(source.record) and self:DecodeValue(self:EncodeValue(source.record)) or { class = source.class }
            record.class = source.class or record.class
            record.model = source.model or record.model
            local defaults = source.defaults or {}
            local authored, reason = self:UpdateEditorRecord(record, defaults)
            if ( !authored or self:ResolveEditorType(authored) != typeID ) then
                marauth.util:PrintWarning("[Build Editor] Invalid catalogue entry " .. typeID .. ":" .. source.id .. ": " .. tostring(reason or "type mismatch"))
                continue
            end

            Add({
                id = "type:" .. typeID .. ":" .. source.id,
                type = typeID,
                name = source.name or definition.label,
                category = source.category or "entities",
                class = record.class,
                model = record.model,
                adminOnly = source.adminOnly == true,
                defaults = self:DecodeValue(self:EncodeValue(defaults)),
                editorDefaults = defaults,
                record = record,
            })
        end
    end

    table.sort(entries, function(left, right)
        if ( left.category != right.category ) then
            return left.category < right.category
        end

        if ( marauth.language:Translate(left.name) != marauth.language:Translate(right.name) ) then
            return marauth.language:Translate(left.name) < marauth.language:Translate(right.name)
        end

        return left.id < right.id
    end)

    self.editorCatalogue = entries
    self.editorCatalogueByID = lookup

    return entries
end

--- Resolves a catalogue identifier against current permission and registration state.
---@param client Player
---@param id string
---@return table|nil
function BUILDER:GetEditorCatalogueEntry(client, id)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !isstring(id) or #id > 512 ) then
        return nil
    end

    if ( string.StartWith(id, "prefab:") ) then
        local key = string.sub(id, 8)
        local prefab = self.prefabs and self.prefabs[key]
        if ( !prefab ) then
            return nil
        end

        return { id = id, type = "prefab", name = prefab.name, category = "prefabs", definition = key }
    end

    if ( !self.editorCatalogueByID ) then
        self:BuildEditorCatalogue()
    end

    local entry = self.editorCatalogueByID[id]
    if ( !entry or !CanUseCategory(client, entry.category) or entry.adminOnly and !client:IsAdmin() ) then
        return nil
    end

    if ( entry.type == "npc" and !marauth.npc:GetDefinition(entry.definition) ) then
        return nil
    end

    if ( entry.type == "lootable" and !marauth.lootable:GetType(entry.definition) ) then
        return nil
    end

    if ( entry.model and !util.IsValidModel(entry.model) ) then
        return nil
    end

    return entry
end

--- Returns an ordered permission-filtered catalogue with live shared prefabs.
---@param client Player
---@param category string
---@return table
function BUILDER:GetEditorCatalogue(client, category)
    local result = {}
    for _, entry in ipairs(self.editorCatalogue or self:BuildEditorCatalogue()) do
        if ( (category == "all" or entry.category == category) and CanUseCategory(client, entry.category) and (!entry.adminOnly or client:IsAdmin()) ) then
            result[#result + 1] = entry
        end
    end

    if ( category == "all" or category == "prefabs" ) then
        for key, prefab in SortedPairs(self.prefabs or {}) do
            result[#result + 1] = {
                id = "prefab:" .. key,
                type = "prefab",
                name = prefab.name,
                category = "prefabs",
                definition = key,
                defaults = { count = #prefab.records }
            }
        end
    end

    return result
end

--- Sends one byte-bounded catalogue page only in response to a builder's request.
---@param client Player
---@param requestID string|number
---@param category string
---@param cursor? number
function BUILDER:HandleEditorCatalogue(client, requestID, category, cursor)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !IsRequestID(requestID) or !CATEGORIES[category] ) then
        return
    end

    if ( !isnumber(cursor or 0) or (cursor or 0) != math.floor(cursor or 0) or (cursor or 0) < 0 ) then
        return
    end

    local state = self:GetState(client)
    if ( (state.nextEditorCatalogue or 0) > CurTime() ) then
        return
    end

    state.nextEditorCatalogue = CurTime() + 0.15
    local transfer = state.editorCatalogueTransfer
    if ( (cursor or 0) == 0 ) then
        transfer = {
            requestID = requestID,
            category = category,
            entries = self:GetEditorCatalogue(client, category),
            cursor = 0
        }
        state.editorCatalogueTransfer = transfer
    elseif ( !transfer or transfer.requestID != requestID or transfer.category != category or transfer.cursor != cursor ) then
        return
    end

    local entries = transfer.entries
    local first = (cursor or 0) + 1
    if ( first > #entries + 1 ) then
        return
    end

    local page, nextCursor = {}, nil
    for index = first, math.min(#entries, first + 23) do
        page[#page + 1] = entries[index]
        local after = index < #entries and index or nil

        net.Start("marauth.builder.editor.catalog")
        net.WriteTable(page, true)
        local bytes = net.BytesWritten()
        net.Abort()

        if ( bytes > MAX_PAGE_BYTES ) then
            table.remove(page)
            nextCursor = index - 1
            break
        end

        nextCursor = after
    end

    if ( #page == 0 and first <= #entries ) then
        net.Start("marauth.builder.editor.result")
            net.WriteBool(false)
            net.WriteString("@builder.server.catalogue_entry_too_large")
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
            net.WriteBool(false)
        net.Send(client)

        return
    end

    transfer.cursor = nextCursor

    net.Start("marauth.builder.editor.catalog")
        net.WriteString(requestID)
        net.WriteString(category)
        net.WriteTable(page, true)
        net.WriteBool(nextCursor != nil)
        if ( nextCursor != nil ) then
            net.WriteUInt(nextCursor, 32)
        end
    net.Send(client)
end

--- Builds a typed inspector projection with no duplicator or gameplay-state tables.
---@param client Player
---@param collection string
---@param id string
---@return table
function BUILDER:GetEditorInspector(client, collection, id)
    local payload = { collection = collection, id = id }
    if ( collection != "placements" and collection != "zones" or !self.layout or !isstring(id) ) then
        payload.error = "@builder.server.invalid_editor_target"
        return payload
    end

    local record = self.layout[collection][id]
    if ( !record ) then
        payload.error = "@builder.server.object_missing"
        return payload
    end

    local bAllowed, reason = self:CanEditRecord(client, record)
    if ( !bAllowed ) then
        payload.error = reason
        return payload
    end

    payload.token = self:GetEditorToken(collection, id)
    payload.type = self:ResolveEditorType(record)
    payload.fields = {}
    for _, field in ipairs(self:GetEditorFields(record)) do
        payload.fields[#payload.fields + 1] = {
            id = field.id,
            label = field.label,
            type = field.type,
            category = field.category,
            minimum = field.minimum,
            maximum = field.maximum,
            choices = field.choices,
            integer = field.integer,
            readOnly = field.readOnly or field.operationReadOnly,
            valueType = field.valueType,
            numericKeys = field.numericKeys,
        }
    end

    payload.values = self:GetEditorValues(record)
    payload.operations = self:GetEditorOperations(record)
    payload.guards = self:GetEditorGuards(collection, id)
    payload.guardToken = self:GetEditorGuardToken(collection, id)

    if ( #payload.guards > 32 ) then
        payload.guards = nil
    end

    return payload
end

-- Fields that place one object in the world, so setting them on a whole selection at once would stack everything in one spot.
local PER_OBJECT_FIELDS = {
    pos = true,
    ang = true,
    mins = true,
    maxs = true,
    center = true,
    origin = true,
    radius = true,
}

--- Whether two selected objects can be edited together: they share an editor type, or they are both zones, whose shapes carry the same settings.
---@param left string Editor type id.
---@param right string Editor type id.
---@return boolean bCompatible
function BUILDER:AreEditorTypesCompatible(left, right)
    return left == right or string.StartWith(left, "zone_") and string.StartWith(right, "zone_")
end

--- Builds one inspector for a whole selection: the fields every selected object has, with the shared value where they all agree and a mixed mark where they do not. Typed maps and fields that place an object are left out, since one value cannot stand for each object's own. Applying it sends one update to every object.
---@param client Player
---@param targets table Array of `{ collection, id }`.
---@return table payload
function BUILDER:GetEditorMultiInspector(client, targets)
    local payload = { collection = "selection", id = tostring(#targets), count = #targets, mixed = {} }
    local fields, values, order, firstType

    for _, target in ipairs(targets) do
        local inspection = self:GetEditorInspector(client, target.collection, target.id)
        if ( inspection.error ) then
            payload.error = inspection.error
            return payload
        end

        if ( firstType and !self:AreEditorTypesCompatible(firstType, inspection.type) ) then
            payload.error = "@builder.server.objects_mixed_settings"
            return payload
        end

        firstType = firstType or inspection.type

        local present = {}
        for _, field in ipairs(inspection.fields) do
            present[field.id] = field
        end

        if ( !fields ) then
            fields, values, order = {}, {}, {}

            for _, field in ipairs(inspection.fields) do
                if ( field.type != "typed_map" and field.type != "vector" and field.type != "angle" and !PER_OBJECT_FIELDS[field.id] ) then
                    fields[field.id] = field
                    values[field.id] = inspection.values[field.id]
                    order[#order + 1] = field.id
                end
            end
        else
            for id, field in pairs(fields) do
                local other = present[id]
                if ( !other or other.type != field.type or !self:ValuesEqual(other.choices, field.choices) ) then
                    fields[id] = nil
                    continue
                end

                field.readOnly = field.readOnly or other.readOnly

                if ( !payload.mixed[id] and !self:ValuesEqual(values[id], inspection.values[id]) ) then
                    payload.mixed[id] = true
                    values[id] = nil
                end
            end
        end

        payload.operations = payload.operations or {}
        for operation, bAllowed in pairs(inspection.operations or {}) do
            if ( payload.operations[operation] == nil or !bAllowed ) then
                payload.operations[operation] = bAllowed
            end
        end
    end

    payload.type = firstType
    payload.fields = {}
    payload.values = {}

    for _, id in ipairs(order or {}) do
        if ( fields[id] ) then
            payload.fields[#payload.fields + 1] = fields[id]
            payload.values[id] = values[id]
        end
    end

    return payload
end

--- Answers an inspector request for a selection of several objects, as `GetEditorMultiInspector` builds it.
---@param client Player
---@param requestID string|number
---@param targets table Array of `{ collection, id }`.
function BUILDER:HandleEditorInspectMany(client, requestID, targets)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !IsRequestID(requestID) or !istable(targets) or #targets < 2 or #targets > MARAUTH_BUILDER_SELECTION_LIMIT ) then
        return
    end

    for _, target in ipairs(targets) do
        if ( !istable(target) or !isstring(target.collection) or !isstring(target.id) or #target.id > 128 ) then
            return
        end
    end

    local state = self:GetState(client)
    if ( (state.nextEditorInspect or 0) > CurTime() ) then
        return
    end

    state.nextEditorInspect = CurTime() + 0.1
    local payload = self:GetEditorMultiInspector(client, targets)

    net.Start("marauth.builder.editor.inspect")
    net.WriteTable(payload)
    local bytes = net.BytesWritten()
    net.Abort()

    if ( bytes > MAX_PAGE_BYTES ) then
        payload = {
            collection = "selection",
            id = tostring(#targets),
            error = "@builder.server.selection_settings_too_large"
        }
    end

    net.Start("marauth.builder.editor.inspect")
        net.WriteUInt(requestID, 32)
        net.WriteTable(payload)
    net.Send(client)
end

--- Answers an authorized on-demand inspector request with a bounded typed projection.
---@param client Player
---@param requestID string|number
---@param collection string
---@param id string
function BUILDER:HandleEditorInspect(client, requestID, collection, id)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !IsRequestID(requestID) or !isstring(collection) or !isstring(id) or #id > 128 ) then
        return
    end

    local state = self:GetState(client)
    if ( (state.nextEditorInspect or 0) > CurTime() ) then
        return
    end

    state.nextEditorInspect = CurTime() + 0.1
    local payload = self:GetEditorInspector(client, collection, id)

    net.Start("marauth.builder.editor.inspect")
    net.WriteTable(payload)
    local bytes = net.BytesWritten()
    net.Abort()

    if ( bytes > MAX_PAGE_BYTES ) then
        payload.guards = nil

        net.Start("marauth.builder.editor.inspect")
        net.WriteTable(payload)
        bytes = net.BytesWritten()
        net.Abort()

        if ( bytes > MAX_PAGE_BYTES ) then
            payload = {
                collection = collection,
                id = id,
                error = "@builder.server.inspector_too_large"
            }
        end
    end

    net.Start("marauth.builder.editor.inspect")
        net.WriteUInt(requestID, 32)
        net.WriteTable(payload)
    net.Send(client)
end

--- Serializes authoring operations through the existing mutation authority and reply channel.
---@param client Player
---@param payload table
---@param length number Size of the received message in bits.
function BUILDER:HandleEditorOperation(client, payload, length)
    if ( !self:CanUse(client) or !self:IsBuilding(client) or !istable(payload) ) then
        return
    end

    local requestID = payload.requestID
    if ( requestID != nil and !IsRequestID(requestID) ) then
        return
    end

    local state = self:GetState(client)
    if ( (state.nextEditorOperation or 0) > CurTime() ) then
        net.Start("marauth.builder.editor.result")
            net.WriteBool(false)
            net.WriteString("@builder.server.wait_edit")
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
            net.WriteBool(false)
        net.Send(client)

        return
    end

    state.nextEditorOperation = CurTime() + 0.1
    if ( length > MAX_OPERATION_BITS ) then
        net.Start("marauth.builder.editor.result")
            net.WriteBool(false)
            net.WriteString("@builder.server.operation_too_large")
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
            net.WriteBool(false)
        net.Send(client)

        return
    end

    self.actionClient = client
    local bCalled, bSuccess, reason, created = pcall(self.RunEditorOperation, self, client, payload)
    self.actionClient = nil

    net.Start("marauth.builder.editor.result")
        net.WriteBool(bCalled and bSuccess == true)
        net.WriteString(bCalled and (reason or "") or tostring(bSuccess))
        net.WriteBool(requestID != nil)
        if ( requestID != nil ) then
            net.WriteString(requestID)
        end
        net.WriteBool(created != nil)
        if ( created != nil ) then
            net.WriteTable(created, true)
        end
    net.Send(client)
end

--- Invalidates content projections after a script reload without touching authored records.
function BUILDER:InvalidateEditorCatalogue()
    self.editorCatalogue, self.editorCatalogueByID = nil, nil
end

net.Receive("marauth.builder.editor.catalog", function(len, client)
    local requestID = net.ReadString()
    local category = net.ReadString()
    local cursor = net.ReadUInt(32)

    BUILDER:HandleEditorCatalogue(client, requestID, category, cursor)
end)

net.Receive("marauth.builder.editor.inspect", function(len, client)
    local requestID = net.ReadUInt(32)
    local collection = net.ReadString()
    local id = net.ReadString()

    BUILDER:HandleEditorInspect(client, requestID, collection, id)
end)

net.Receive("marauth.builder.editor.inspect_many", function(len, client)
    local requestID = net.ReadUInt(32)
    local targets = net.ReadTable()

    BUILDER:HandleEditorInspectMany(client, requestID, targets)
end)

net.Receive("marauth.builder.editor.operation", function(len, client)
    local payload = net.ReadTable()

    BUILDER:HandleEditorOperation(client, payload, len)
end)

hook.Add("OnReloaded", "marauth.builder.EditorCatalogue", function()
    BUILDER:InvalidateEditorCatalogue()
end)
