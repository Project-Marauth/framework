local BUILDER = marauth.builder
BUILDER.editor = BUILDER.editor or {}

local EDITOR = BUILDER.editor
local AXES = { "x", "y", "z" }
local FALLBACK_MINS = Vector(-8, -8, -8)
local FALLBACK_MAXS = Vector(8, 8, 8)
local SUBMITTED_PREVIEW_TIMEOUT = 8
local HIDDEN_PATH = "marauth/world_editor/hidden_%s.json"
local ZONE_FALLBACK_DEPTH = 128
local ZONE_ENTRY = { id = "zone:box", type = "zone_box", name = "@builder.shared.type.zone_box", category = "zones" }
local PREVIEW_GEOMETRY_TOLERANCE = 0.01
local VISIBILITY_TYPES = {
    zones = { option = "builder.editorShowZones", name = "@builder.client.visibility.zones" },
    props = { option = "builder.editorShowProps", name = "@builder.client.visibility.props" },
    npcs = { option = "builder.editorShowNPCs", name = "@builder.client.visibility.npcs" },
    lootables = { option = "builder.editorShowLootables", name = "@builder.client.visibility.lootables" },
    spawns = { option = "builder.editorShowSpawns", name = "@builder.client.visibility.spawns" },
    entities = { option = "builder.editorShowEntities", name = "@builder.client.visibility.entities" },
    map = { option = "builder.editorShowMap", name = "@builder.client.visibility.map" },
}
local PERSPECTIVE_BOUNDS_TYPES = {
    objects = { option = "builder.editorPerspectiveObjectBounds", name = "@builder.client.perspective.objects" },
    zones = { option = "builder.editorPerspectiveZoneBounds", name = "@builder.client.perspective.zones" },
}

--- Fits independently weighted model bones to authored positions in the model's local space.
---@param entity Entity
local function BuildPreviewBones(entity)
    for bone, position in pairs(entity.builderBonePositions or {}) do
        local matrix = entity:GetBoneMatrix(bone)
        if ( matrix ) then
            matrix:SetTranslation(entity:LocalToWorld(position))
            entity:SetBoneMatrix(bone, matrix)
        end
    end
end

--- Applies optional local bone targets without changing the live entity or its skeleton.
---@param entity Entity
---@param positions? table<string, Vector>
function EDITOR:PosePreviewModel(entity, positions)
    entity.builderBonePositions = {}

    if ( !istable(positions) ) then
        return
    end

    if ( !entity.builderBoneCallback ) then
        entity.builderBoneCallback = entity:AddCallback("BuildBonePositions", BuildPreviewBones)
    end

    local mins, maxs

    for name, position in pairs(positions) do
        local bone = entity:LookupBone(name)
        if ( bone and isvector(position) ) then
            entity.builderBonePositions[bone] = position
            mins = mins or Vector(position)
            maxs = maxs or Vector(position)
            for _, axis in ipairs(AXES) do
                mins[axis] = math.min(mins[axis], position[axis])
                maxs[axis] = math.max(maxs[axis], position[axis])
            end
        end
    end

    if ( mins ) then
        local padding = Vector(1, 1, 1)
        entity:SetRenderBounds(mins - padding, maxs + padding)
    end

    entity:InvalidateBoneCache()
end

--- Compares replicated coordinates with local previews at engine float precision.
---@param left Vector
---@param right Vector
---@return boolean
local function PreviewVectorsEqual(left, right)
    if ( !isvector(left) or !isvector(right) ) then
        return false
    end

    return math.abs(left.x - right.x) <= PREVIEW_GEOMETRY_TOLERANCE and math.abs(left.y - right.y) <= PREVIEW_GEOMETRY_TOLERANCE and math.abs(left.z - right.z) <= PREVIEW_GEOMETRY_TOLERANCE
end

--- Compares wrapped replicated angles with the completed local orientation.
---@param left Angle
---@param right Angle
---@return boolean
local function PreviewAnglesEqual(left, right)
    if ( !isangle(left) or !isangle(right) ) then
        return false
    end

    for _, axis in ipairs({ "p", "y", "r" }) do
        local difference = (left[axis] - right[axis] + 180) % 360 - 180

        if ( math.abs(difference) > PREVIEW_GEOMETRY_TOLERANCE ) then
            return false
        end
    end

    return true
end

--- Copies authored tables and mutable geometry without sharing preview coordinates with saved records.
---@param value any
---@param copies? table
---@return any
function EDITOR:CopyAuthoredValue(value, copies)
    if ( isvector(value) ) then
        return Vector(value.x, value.y, value.z)
    end

    if ( isangle(value) ) then
        return Angle(value.p, value.y, value.r)
    end

    if ( !istable(value) ) then
        return value
    end

    copies = copies or {}

    if ( copies[value] ) then
        return copies[value]
    end

    local copy = setmetatable({}, getmetatable(value))
    copies[value] = copy

    for key, child in pairs(value) do
        copy[key] = self:CopyAuthoredValue(child, copies)
    end

    return copy
end

--- Returns the typed identity of an editor object.
---@param collection string
---@param id string
---@return string
function EDITOR:Key(collection, id)
    return collection .. ":" .. id
end

--- Returns whether the authoring workspace currently owns its input.
---@return boolean
function EDITOR:IsActive()
    return IsValid(self.frame) and self.frame:IsVisible() and BUILDER:IsBuilding(LocalPlayer())
end

--- Builds a cached authored projection independently of live entity availability.
---@return table
function EDITOR:GetRecords()
    local mirror = BUILDER:GetMirror()
    local zones = marauth.zone and marauth.zone.stored or {}
    if ( self.recordSource == mirror and self.zoneSource == zones and self.records ) then
        return self.records
    end

    self.recordSource = mirror
    self.zoneSource = zones
    self.records = {}
    self.recordIndex = {}
    local summaries = {}

    for _, source in ipairs(mirror) do
        if ( source.kind == "zone" ) then
            summaries[source.id] = source
        end

        local record = self:CopyAuthoredValue(source)
        record.collection = source.kind == "zone" and "zones" or "placements"
        if ( record.collection == "zones" and zones[source.id] ) then
            continue
        end

        record.pos = record.pos or vector_origin
        record.ang = record.ang or angle_zero
        self.records[#self.records + 1] = record
        self.recordIndex[self:Key(record.collection, record.id)] = record
    end

    for id, source in SortedPairs(zones) do
        local record = self:CopyAuthoredValue(source)
        record.collection = "zones"
        record.id = id
        record.kind = "zone"
        record.token = source._editToken
        local summary = summaries[id]
        if ( summary ) then
            record.protected = summary.protected
            record.protectorName = summary.protectorName
            record.error = summary.error
            record.token = summary.token or record.token
        end

        record.editorType = "zone_" .. tostring(source.type)
        record.ang = angle_zero
        self:UpdateZoneBounds(record)
        self.records[#self.records + 1] = record
        self.recordIndex[self:Key("zones", id)] = record
    end

    return self.records
end

--- Classifies authored records for personal editor visibility.
---@param record table
---@return string
function EDITOR:GetVisibilityCategory(record)
    if ( record.collection == "zones" or record.kind == "zone" or string.StartWith(record.editorType or "", "zone_") ) then
        return "zones"
    end

    local typeID = record.editorType != "entity" and record.editorType or record.kind
    local class = record.class or ""
    if ( typeID == "prop" or class == "prop_physics" or class == "prop_physics_multiplayer" or class == "prop_dynamic" or class == "prop_dynamic_override" ) then
        return "props"
    elseif ( typeID == "npc" or class == "marauth_npc" or string.StartWith(class, "npc_") ) then
        return "npcs"
    elseif ( typeID == "lootable" or record.lootType or class == "marauth_base_lootable" ) then
        return "lootables"
    elseif ( typeID == "spawn" ) then
        return "spawns"
    end

    return "entities"
end

--- Refreshes personal visibility and discards selection or drafts that became hidden.
---@param bForce? boolean Rebuild even if no category changed, because an individual object was hidden.
function EDITOR:RefreshVisibility(bForce)
    local previous = self.visibility
    local visibility = {}
    local bChanged = previous == nil or bForce == true
    for category, definition in pairs(VISIBILITY_TYPES) do
        visibility[category] = marauth.option:Get(definition.option, true) != false

        if ( previous and previous[category] != visibility[category] ) then
            bChanged = true
        end
    end

    self.visibility = visibility

    if ( !bChanged ) then
        return
    end

    self.visibilityRevision = (self.visibilityRevision or 0) + 1
    self.visibleRecords = nil
    local selection, order = {}, {}
    local bSelectionChanged = false
    for _, key in ipairs(self.selectionOrder or {}) do
        local reference = self.selection and self.selection[key]
        local record = reference and self:GetRecord(reference.collection, reference.id)
        if ( record and self:IsRecordVisible(record) ) then
            selection[key] = reference
            order[#order + 1] = key
        else
            bSelectionChanged = true
        end
    end

    self.selection, self.selectionOrder = selection, order
    local bCancelDraft = bSelectionChanged
    for _, record in ipairs(self.draft and !self.draft.bPlacement and self.draft.records or {}) do
        if ( !self:IsRecordVisible(record) ) then
            bCancelDraft = true
            break
        end
    end

    if ( bCancelDraft ) then
        self:CancelDraft()
    end

    if ( bSelectionChanged ) then
        hook.Run("MarauthBuilderEditorSelectionChanged")
    end

    hook.Run("MarauthBuilderEditorVisibilityChanged")
end

--- Returns whether a personal editor category is visible.
---@param category string
---@return boolean
function EDITOR:IsTypeVisible(category)
    if ( !self.visibility ) then
        self:RefreshVisibility()
    end

    return self.visibility[category] != false
end

--- Stores a personal visibility preference without altering the authored layout.
---@param category string
---@param bVisible boolean
function EDITOR:SetTypeVisible(category, bVisible)
    local definition = VISIBILITY_TYPES[category]
    if ( !definition or !isbool(bVisible) ) then
        return
    end

    marauth.option:Set(definition.option, bVisible)
    self:RefreshVisibility()
end

--- Returns the set of objects hidden on this map, loading it the first time it is needed.
---@return table<string, boolean>
function EDITOR:GetHiddenRecords()
    local map = game.GetMap()

    if ( !self.hiddenRecords or self.hiddenMap != map ) then
        self.hiddenMap = map
        self.hiddenRecords = marauth.util:ReadJSON(string.format(HIDDEN_PATH, map)) or {}
    end

    return self.hiddenRecords
end

--- Returns whether one object has been hidden on its own, separately from its category.
---@param record table
---@return boolean
function EDITOR:IsRecordHidden(record)
    return self:GetHiddenRecords()[self:Key(record.collection, record.id)] == true
end

--- Hides or shows specific objects for this builder only, remembered per map. Nothing about the saved layout or gameplay changes.
---@param records table
---@param bHidden boolean
function EDITOR:SetRecordsHidden(records, bHidden)
    local hidden = self:GetHiddenRecords()

    for _, record in ipairs(records) do
        hidden[self:Key(record.collection, record.id)] = bHidden == true and true or nil
    end

    marauth.util:WriteJSON(string.format(HIDDEN_PATH, game.GetMap()), hidden)
    self:RefreshVisibility(true)
end

--- Returns how many existing objects are hidden on their own.
---@return number
function EDITOR:GetHiddenCount()
    local count = 0

    for _, record in ipairs(self:GetRecords()) do
        if ( self:IsRecordHidden(record) ) then
            count = count + 1
        end
    end

    return count
end

--- Brings every individually hidden object back.
function EDITOR:ShowAllHidden()
    self.hiddenRecords = {}
    marauth.util:WriteJSON(string.format(HIDDEN_PATH, game.GetMap()), self.hiddenRecords)
    self:RefreshVisibility(true)
end

--- Returns whether a record participates in this editor's overlays and picking.
---@param record table
---@return boolean
function EDITOR:IsRecordVisible(record)
    return self:IsTypeVisible(self:GetVisibilityCategory(record)) and !self:IsRecordHidden(record)
end

--- Returns what the object tree lists: everything in a visible category, keeping individually hidden objects so they can be shown again.
---@return table
function EDITOR:GetBrowsableRecords()
    local records = {}

    for _, record in ipairs(self:GetRecords()) do
        if ( self:IsTypeVisible(self:GetVisibilityCategory(record)) ) then
            records[#records + 1] = record
        end
    end

    return records
end

--- Returns a personal perspective bounds preference independently of object visibility.
---@param category string
---@return boolean
function EDITOR:IsPerspectiveBoundsVisible(category)
    local definition = PERSPECTIVE_BOUNDS_TYPES[category]

    return definition != nil and marauth.option:Get(definition.option, true) != false
end

--- Stores a personal bounds preference without changing selection, drafts, or saved records.
---@param category string
---@param bVisible boolean
function EDITOR:SetPerspectiveBoundsVisible(category, bVisible)
    local definition = PERSPECTIVE_BOUNDS_TYPES[category]

    if ( !definition or !isbool(bVisible) ) then
        return
    end

    marauth.option:Set(definition.option, bVisible)
end

--- Returns whether a visible authored record may display bounds in the perspective view.
---@param record table
---@return boolean
function EDITOR:ArePerspectiveBoundsVisible(record)
    if ( !istable(record) or !self:IsRecordVisible(record) ) then
        return false
    end

    local category = self:GetVisibilityCategory(record) == "zones" and "zones" or "objects"

    return self:IsPerspectiveBoundsVisible(category)
end

--- Reuses a filtered projection while retaining every authoritative record in GetRecords.
---@return table
function EDITOR:GetVisibleRecords()
    local records = self:GetRecords()

    if ( !self.visibility ) then
        self:RefreshVisibility()
    end

    if ( self.visibleSource == records and self.visibleRevision == self.visibilityRevision and self.visibleRecords ) then
        return self.visibleRecords
    end

    self.visibleSource = records
    self.visibleRevision = self.visibilityRevision
    self.visibleRecords = {}
    for _, record in ipairs(records) do
        if ( self:IsRecordVisible(record) ) then
            self.visibleRecords[#self.visibleRecords + 1] = record
        end
    end

    return self.visibleRecords
end

--- Resolves one authored object by its collection and stable identifier.
---@param collection string
---@param id string
---@return table|nil
function EDITOR:GetRecord(collection, id)
    self:GetRecords()
    return self.recordIndex[self:Key(collection, id)]
end

--- Updates a zone's local display bounds after a geometry draft changes.
---@param record table
function EDITOR:UpdateZoneBounds(record)
    self:InvalidateBounds(record)

    if ( record.type == "box" and isvector(record.mins) and isvector(record.maxs) ) then
        record.pos = (record.mins + record.maxs) * 0.5
        record.boundsMins = record.mins - record.pos
        record.boundsMaxs = record.maxs - record.pos
    else
        record.pos = record.center or record.origin or record.pos or vector_origin
        local radius = math.max(tonumber(record.radius) or 0, 8)
        local extent = Vector(radius, radius, radius)
        record.boundsMins = -extent
        record.boundsMaxs = extent
    end
end

--- Releases cached geometry after a local authored transform changes.
---@param record table
function EDITOR:InvalidateBounds(record)
    record.editorCorners = nil
    record.editorWorldMins = nil
    record.editorWorldMaxs = nil

    if ( self.previewGeometryCache ) then
        self.previewGeometryCache[record] = nil
    end
end

--- Reuses one composite geometry calculation across the editor's viewports until the record changes.
---@param record table
---@return table|nil
function EDITOR:GetPreviewGeometry(record)
    self.previewGeometryCache = self.previewGeometryCache or setmetatable({}, { __mode = "k" })
    local cached = self.previewGeometryCache[record]
    if ( cached != nil ) then
        return cached != false and cached or nil
    end

    local geometry = BUILDER:GetPreviewGeometry(record)
    self.previewGeometryCache[record] = geometry or false

    return geometry
end

--- Returns authored local bounds, with a selectable marker for unavailable geometry.
---@param record table
---@return Vector
---@return Vector
function EDITOR:GetBounds(record)
    local geometry = self:GetPreviewGeometry(record)
    if ( geometry and isvector(geometry.mins) and isvector(geometry.maxs) ) then
        return geometry.mins, geometry.maxs
    end

    if ( isvector(record.boundsMins) and isvector(record.boundsMaxs) ) then
        return record.boundsMins, record.boundsMaxs
    end

    if ( isstring(record.model) and record.model != "" and isfunction(util.GetModelInfo) ) then
        self.modelBounds = self.modelBounds or {}
        local bounds = self.modelBounds[record.model]

        if ( !bounds ) then
            local bSuccess, info = pcall(util.GetModelInfo, record.model)
            local mins, maxs = bSuccess and istable(info) and info.HullMin, bSuccess and istable(info) and info.HullMax

            if ( isvector(mins) and isvector(maxs) and BUILDER:IsFiniteTransform(mins) and BUILDER:IsFiniteTransform(maxs) and mins.x <= maxs.x and mins.y <= maxs.y and mins.z <= maxs.z and mins:DistToSqr(maxs) >= 1 ) then
                bounds = { mins, maxs }
                self.modelBounds[record.model] = bounds
            end
        end

        if ( bounds ) then
            local scale = tonumber(record.appearance and record.appearance.scale) or 1

            if ( scale != scale or scale <= 0 or scale == math.huge ) then
                scale = 1
            end

            scale = math.Clamp(scale, 0.01, 100)
            return bounds[1] * scale, bounds[2] * scale
        end
    end

    return FALLBACK_MINS, FALLBACK_MAXS
end

--- Returns the eight authored world corners used by picking and alignment.
---@param record table
---@return table
function EDITOR:GetCorners(record)
    if ( record.editorCorners ) then
        return record.editorCorners
    end

    local mins, maxs = self:GetBounds(record)
    local corners = {}
    for x = 0, 1 do
        for y = 0, 1 do
            for z = 0, 1 do
                local point = Vector(x == 0 and mins.x or maxs.x, y == 0 and mins.y or maxs.y, z == 0 and mins.z or maxs.z)
                corners[#corners + 1] = LocalToWorld(point, angle_zero, record.pos or vector_origin, record.ang or angle_zero)
            end
        end
    end

    record.editorCorners = corners

    return corners
end

--- Returns axis-aligned world bounds around an authored oriented object.
---@param record table
---@return Vector
---@return Vector
function EDITOR:GetWorldBounds(record)
    if ( record.editorWorldMins ) then
        return record.editorWorldMins, record.editorWorldMaxs
    end

    local mins = Vector(math.huge, math.huge, math.huge)
    local maxs = Vector(-math.huge, -math.huge, -math.huge)
    for _, point in ipairs(self:GetCorners(record)) do
        for _, axis in ipairs(AXES) do
            mins[axis] = math.min(mins[axis], point[axis])
            maxs[axis] = math.max(maxs[axis], point[axis])
        end
    end

    record.editorWorldMins = mins
    record.editorWorldMaxs = maxs

    return mins, maxs
end

--- Returns selection references with the versions captured when selected.
---@return table
function EDITOR:GetTargets()
    self.selection = self.selection or {}
    self.selectionOrder = self.selectionOrder or {}
    local targets = {}
    for _, key in ipairs(self.selectionOrder) do
        local reference = self.selection[key]
        local record = reference and self:GetRecord(reference.collection, reference.id)
        if ( record and self:IsRecordVisible(record) ) then
            local target = table.Copy(reference)
            target.token = record.token
            targets[#targets + 1] = target
        end
    end

    return targets
end

--- Returns the axis-aligned box around a list of authored records.
---@param records table
---@return Vector|nil
---@return Vector|nil
function EDITOR:GetRecordsBounds(records)
    local mins, maxs

    for _, record in ipairs(records) do
        local low, high = self:GetWorldBounds(record)

        if ( !mins ) then
            mins, maxs = Vector(low.x, low.y, low.z), Vector(high.x, high.y, high.z)
        else
            for _, axis in ipairs(AXES) do
                mins[axis] = math.min(mins[axis], low[axis])
                maxs[axis] = math.max(maxs[axis], high[axis])
            end
        end
    end

    return mins, maxs
end

--- Returns the box around the live preview, or the selection when there is none, cached for the frame because every view asks.
---@return Vector|nil
---@return Vector|nil
function EDITOR:GetSelectionBounds()
    local frame = FrameNumber()

    if ( self.selectionBoundsFrame == frame ) then
        return self.selectionMins, self.selectionMaxs
    end

    local records = self.draft and self.draft.records

    if ( !records ) then
        records = {}

        for _, target in ipairs(self:GetTargets()) do
            records[#records + 1] = self:GetRecord(target.collection, target.id)
        end
    end

    self.selectionBoundsFrame = frame
    self.selectionMins, self.selectionMaxs = self:GetRecordsBounds(records)

    return self.selectionMins, self.selectionMaxs
end

--- Adds or removes an object without altering the Sandbox selection.
---@param collection string
---@param id string
---@param bSelected? boolean
function EDITOR:Select(collection, id, bSelected)
    local members = self:GetSelectionMembers(collection, id)
    if ( #members == 0 ) then
        return
    end

    self.selection = self.selection or {}
    local key = self:Key(collection, id)
    if ( bSelected == nil ) then
        bSelected = self.selection[key] == nil
    end

    return self:ApplySelectionMembers(members, bSelected, false)
end

--- Returns the complete visible group and linked-zone closure for one picked object.
---@param collection string
---@param id string
---@return table
function EDITOR:GetSelectionMembers(collection, id)
    return self:ExpandSelectionMembers({ { collection = collection, id = id } })
end

--- Expands a completed visible hit set through groups and linked zones in one bounded layout pass.
---@param targets table
---@return table
function EDITOR:ExpandSelectionMembers(targets)
    local records, seen = {}, {}
    for _, target in ipairs(targets) do
        local record = self:GetRecord(target.collection, target.id)
        local key = self:Key(target.collection, target.id)
        if ( record and self:IsRecordVisible(record) and !seen[key] ) then
            seen[key] = true
            records[#records + 1] = record
        end
    end

    local groups, logicalZones = {}, {}
    if ( !self.bIgnoreGroups and #records > 0 ) then
        for _, record in ipairs(self:GetVisibleRecords()) do
            if ( isstring(record.group) and record.group != "" ) then
                groups[record.group] = groups[record.group] or {}
                groups[record.group][#groups[record.group] + 1] = record
            end

            if ( record.collection == "zones" and isstring(record.logicalID) and record.logicalID != "" ) then
                logicalZones[record.logicalID] = logicalZones[record.logicalID] or {}
                logicalZones[record.logicalID][#logicalZones[record.logicalID] + 1] = record
            end
        end
    end

    local members = {}
    local index = 1
    while ( index <= #records ) do
        local record = records[index]
        index = index + 1
        members[#members + 1] = { collection = record.collection, id = record.id, token = record.token }
        local linked = {}
        if ( record.group and groups[record.group] ) then
            linked[#linked + 1] = groups[record.group]
            groups[record.group] = nil
        end

        if ( record.collection == "zones" and record.logicalID and logicalZones[record.logicalID] ) then
            linked[#linked + 1] = logicalZones[record.logicalID]
            logicalZones[record.logicalID] = nil
        end

        for _, relations in ipairs(linked) do
            for _, related in ipairs(relations) do
                local key = self:Key(related.collection, related.id)
                if ( !seen[key] ) then
                    seen[key] = true
                    records[#records + 1] = related
                end
            end
        end
    end

    return members
end

--- Applies completed rectangle hits with group expansion and atomic selection-limit validation.
---@param targets table
---@param bAdd boolean
---@return boolean
function EDITOR:SelectArea(targets, bAdd)
    return self:ApplySelectionMembers(self:ExpandSelectionMembers(targets), true, !bAdd)
end

--- Updates all visible members atomically and rejects selection-limit overflow without changing the prior selection.
---@param members table
---@param bSelected boolean
---@param bReplace boolean
---@return boolean
function EDITOR:ApplySelectionMembers(members, bSelected, bReplace)
    local memberKeys, targets, chosen = {}, {}, {}
    for _, member in ipairs(members) do
        memberKeys[self:Key(member.collection, member.id)] = true
    end

    if ( !bReplace ) then
        for _, target in ipairs(self:GetTargets()) do
            local key = self:Key(target.collection, target.id)
            if ( bSelected or !memberKeys[key] ) then
                targets[#targets + 1] = target
                chosen[key] = true
            end
        end
    end

    if ( bSelected ) then
        for _, member in ipairs(members) do
            local key = self:Key(member.collection, member.id)
            if ( !chosen[key] ) then
                targets[#targets + 1] = member
                chosen[key] = true
            end
        end
    end

    if ( #targets > MARAUTH_BUILDER_SELECTION_LIMIT ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.group_exceeds_selection", MARAUTH_BUILDER_SELECTION_LIMIT), false)
        end

        return false
    end

    self:SetSelection(targets)

    return true
end

--- Selects or toggles one picked visible group, preserving selected objects for a drag unless Ignore Groups is enabled.
---@param collection string
---@param id string
---@param bAdd boolean
---@return boolean
function EDITOR:SelectHit(collection, id, bAdd)
    local members = self:GetSelectionMembers(collection, id)
    if ( #members == 0 ) then
        return false
    end

    local bPickedSelected = self.selection and self.selection[self:Key(collection, id)] != nil
    if ( bAdd ) then
        return self:ApplySelectionMembers(members, !bPickedSelected, false)
    end

    return self:ApplySelectionMembers(members, true, self.bIgnoreGroups or !bPickedSelected)
end

--- Clears editor selection and every unsent local draft.
function EDITOR:ClearSelection()
    self:CancelDraft()
    self.selection = {}
    self.selectionOrder = {}
    hook.Run("MarauthBuilderEditorSelectionChanged")
end

--- Replaces or extends selection atomically so rectangle selection triggers one inspection.
---@param targets table
---@param bAdd? boolean
function EDITOR:SetSelection(targets, bAdd)
    self:CancelDraft()
    self.selection = bAdd and self.selection or {}
    self.selectionOrder = bAdd and self.selectionOrder or {}
    self.selection = self.selection or {}
    self.selectionOrder = self.selectionOrder or {}
    for _, target in ipairs(targets) do
        local record = self:GetRecord(target.collection, target.id)
        local key = self:Key(target.collection, target.id)
        if ( record and self:IsRecordVisible(record) and !self.selection[key] and #self.selectionOrder < MARAUTH_BUILDER_SELECTION_LIMIT ) then
            self.selection[key] = { collection = target.collection, id = target.id, token = record.token }
            self.selectionOrder[#self.selectionOrder + 1] = key
        end
    end

    hook.Run("MarauthBuilderEditorSelectionChanged")
end

--- Intersects authoring capabilities across the complete typed selection.
---@param targets? table
---@return table
function EDITOR:GetSupportedOperations(targets)
    local supported = {}
    local collection

    for _, target in ipairs(targets or self:GetTargets()) do
        local record = self:GetRecord(target.collection, target.id)
        if ( !record ) then
            return { duplicate = false, transform = false, update = false, remove = false }
        end

        if ( collection and collection != target.collection ) then
            supported.duplicate = false
        end

        collection = target.collection
        local operations = record.operations or (BUILDER.GetEditorOperations and BUILDER:GetEditorOperations(record)) or {}
        for operation, bAllowed in pairs(operations) do
            if ( !bAllowed ) then
                supported[operation] = false
            end
        end
    end

    return supported
end

--- Returns the capabilities available for the selected authored object types.
---@return table
function EDITOR:GetSupportedTools()
    local targets = self:GetTargets()
    local tools = { select = true, zone = LocalPlayer():HasPrivilege(MARAUTH_PRIV_EDIT_ZONES), move = #targets > 0, rotate = #targets > 0, resize = #targets == 1 }
    for _, target in ipairs(targets) do
        local record = self:GetRecord(target.collection, target.id)
        local operations = record.operations or {}
        for _, tool in ipairs({ "move", "rotate", "resize" }) do
            if ( operations[tool] == false or operations.transform == false or record.error ) then
                tools[tool] = false
            end
        end

        if ( target.collection == "zones" and record.type == "box" ) then
            tools.rotate = false
        end

        if ( target.collection == "placements" and (!isstring(record.model) or record.model == "") ) then
            tools.resize = false
        end
    end

    return tools
end

--- Chooses an editor tool and releases the previous local gesture.
---@param tool string
function EDITOR:SetTool(tool)
    if ( self.submittedPreview ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.wait_edit_preview"), false)
        end

        return
    end

    if ( !({ select = true, zone = true, move = true, rotate = true, resize = true })[tool] ) then
        return
    end

    if ( tool != "select" and !self:GetSupportedTools()[tool] ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get(tool == "rotate" and "builder.client.box_zone_grid" or "builder.client.choose_supported_tool"), false)
        end

        return
    end

    self:CancelDraft()
    self.tool = tool

    for _, viewport in pairs(self.viewports or {}) do
        viewport.bMagnify = false
        viewport.bCameraNavigation = false
    end

    hook.Run("MarauthBuilderEditorToolChanged", tool)
end

--- Applies the workspace's grid setting to a value.
---@param value number
---@return number
function EDITOR:SnapNumber(value)
    if ( self.bSnap == false or input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT) ) then
        return value
    end

    local grid = math.Clamp(tonumber(self.grid) or 16, 1, 1024)

    return math.Round(value / grid) * grid
end

--- Applies grid snapping in world coordinates.
---@param value Vector
---@return Vector
function EDITOR:SnapVector(value)
    return Vector(self:SnapNumber(value.x), self:SnapNumber(value.y), self:SnapNumber(value.z))
end

--- Initializes an ephemeral authoring workspace without changing the player or layout.
function EDITOR:Reset()
    self:Release()
    local client = LocalPlayer()
    self.camera = { pos = client:EyePos(), ang = client:EyeAngles() }
    self.focus = client:EyePos() + client:EyeAngles():Forward() * 256
    self.zoom = self.zoom or 2
    self.grid = self.grid or 16
    self.bSnap = self.bSnap != false
    self.tool = "select"
    self.selection = {}
    self.selectionOrder = {}
    self.recordSource = nil
    self.zoneSource = nil
    self:GetRecords()
end

--- Removes only the editor's client-owned preview models and pending gestures.
function EDITOR:Release()
    self:CancelDraft()
    self.pendingOperation = nil
    self.activeViewport = nil
    self.renderingView = false
end

--- Removes an unsent operation without networking or saving.
function EDITOR:CancelDraft()
    for _, ghost in ipairs(self.ghosts or {}) do
        if ( IsValid(ghost.entity) ) then
            ghost.entity:Remove()
        end
    end

    self.ghosts = {}
    self.draft = nil
    self.submittedPreview = nil
    hook.Run("MarauthBuilderEditorDraftChanged")
end

--- Compares only displayed authored geometry, leaving gameplay and inspector-only state untouched.
---@param left table
---@param right table
---@return boolean
function EDITOR:PreviewGeometryEqual(left, right)
    if ( !left or !right or left.collection != right.collection ) then
        return false
    end

    if ( left.collection == "zones" ) then
        if ( left.type != right.type ) then
            return false
        end

        if ( left.type == "box" ) then
            return PreviewVectorsEqual(left.mins, right.mins) and PreviewVectorsEqual(left.maxs, right.maxs)
        end

        return PreviewVectorsEqual(left.center or left.origin or left.pos, right.center or right.origin or right.pos) and math.abs((tonumber(left.radius) or 0) - (tonumber(right.radius) or 0)) <= PREVIEW_GEOMETRY_TOLERANCE
    end

    local leftScale = tonumber(left.appearance and left.appearance.scale) or 1
    local rightScale = tonumber(right.appearance and right.appearance.scale) or 1

    return PreviewVectorsEqual(left.pos, right.pos) and PreviewAnglesEqual(left.ang or angle_zero, right.ang or angle_zero) and math.abs(leftScale - rightScale) <= 0.0001
end

--- Retains a completed visual edit until its reply and matching authored projection arrive.
---@param draft table
---@param requestID string
function EDITOR:RetainSubmittedPreview(draft, requestID)
    if ( draft.action == "update" and #draft.records == 1 ) then
        local record = draft.records[1]

        for _, field in ipairs({ "pos", "ang", "mins", "maxs", "center", "origin", "radius" }) do
            if ( draft.values[field] != nil ) then
                record[field] = self:CopyAuthoredValue(draft.values[field])
            end
        end

        if ( draft.values.modelScale != nil ) then
            local previousScale = tonumber(record.appearance and record.appearance.scale) or 1
            local scale = tonumber(draft.values.modelScale)

            if ( scale and scale > 0 and scale < math.huge and previousScale > 0 and previousScale < math.huge ) then
                local ratio = scale / previousScale

                if ( isvector(record.boundsMins) and isvector(record.boundsMaxs) ) then
                    record.boundsMins = record.boundsMins * ratio
                    record.boundsMaxs = record.boundsMaxs * ratio
                end
            end

            record.appearance = record.appearance or {}
            record.appearance.scale = draft.values.modelScale
        end

        self:InvalidateBounds(record)

        if ( record.collection == "zones" ) then
            self:UpdateZoneBounds(record)
        end

        self:UpdateGhosts()
    end

    draft.bSubmitted = true
    self.submittedPreview = {
        requestID = requestID,
        draft = draft,
        startedAt = RealTime(),
        bAcknowledged = false,
    }
end

--- Removes only the matching submitted visual edit without replaying or cancelling server work.
---@param requestID string
function EDITOR:ClearSubmittedPreview(requestID)
    local submitted = self.submittedPreview

    if ( !submitted or submitted.requestID != requestID ) then
        return
    end

    if ( self.draft == submitted.draft ) then
        self.bClearingSubmittedPreview = true
        self:CancelDraft()
        self.bClearingSubmittedPreview = nil
    else
        self.submittedPreview = nil
    end
end

--- Marks only a correlated reply; rejection immediately releases the local display.
---@param bSuccess boolean
---@param requestID string
---@param created? table References to the copies the edit made.
function EDITOR:ReceiveSubmittedPreviewResult(bSuccess, requestID, created)
    local submitted = self.submittedPreview

    if ( !submitted or submitted.requestID != requestID ) then
        return
    end

    if ( !bSuccess ) then
        self:ClearSubmittedPreview(requestID)
        return
    end

    submitted.bAcknowledged = true
    submitted.created = created
    submitted.expiresAt = RealTime() + SUBMITTED_PREVIEW_TIMEOUT
    self:ThinkSubmittedPreview()
end

--- Returns whether an acknowledged edit has reached the local records: every copy it made, or the new geometry and version of every object it changed.
---@param submitted table
---@return boolean
function EDITOR:IsSubmittedPreviewReady(submitted)
    local draft = submitted.draft

    if ( draft.action == "duplicate" ) then
        for _, target in ipairs(submitted.created or {}) do
            if ( !self:GetRecord(target.collection, target.id) ) then
                return false
            end
        end

        return true
    end

    for index, target in ipairs(draft.targets) do
        local record = self:GetRecord(target.collection, target.id)
        local preview = draft.records[index]
        local bUnchanged = self:PreviewGeometryEqual(preview, draft.originals[index])

        if ( !record or !self:PreviewGeometryEqual(record, preview) or !bUnchanged and (!record.token or record.token == target.token) ) then
            return false
        end
    end

    return true
end

--- Releases acknowledged previews only when every affected geometry version is available, then moves the selection onto any copies so the next Shift+drag carries on from them instead of stamping the original again.
function EDITOR:ThinkSubmittedPreview()
    local submitted = self.submittedPreview

    if ( !submitted or !submitted.bAcknowledged ) then
        return
    end

    if ( self.draft != submitted.draft ) then
        self.submittedPreview = nil
        return
    end

    if ( self:IsSubmittedPreviewReady(submitted) ) then
        self:ClearSubmittedPreview(submitted.requestID)

        if ( submitted.created ) then
            self:SetSelection(submitted.created)
        end
    elseif ( RealTime() >= submitted.expiresAt ) then
        self:ClearSubmittedPreview(submitted.requestID)
        BUILDER:Request()

        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.edit_view_missing"), false)
        end
    end
end

--- Captures selected versions and authored transforms at the start of one gesture.
---@param action string
---@return table|nil
function EDITOR:BeginDraft(action)
    if ( self.pendingOperation or self.submittedPreview ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.wait_edit_update"), false)
        end

        return
    end

    local targets = self:GetTargets()
    if ( #targets == 0 ) then
        return
    end

    self:CancelDraft()
    local records = {}
    local pivot = vector_origin
    local guards
    local inspection = self.inspection
    for _, target in ipairs(targets) do
        local record = self:GetRecord(target.collection, target.id)
        records[#records + 1] = self:CopyAuthoredValue(record)
        pivot = pivot + record.pos

        if ( inspection and target.collection == inspection.collection and target.id == inspection.id and target.token == inspection.token ) then
            target.guardToken = target.guardToken or inspection.guardToken
            guards = self:CopyAuthoredValue(inspection.guards)
        end
    end

    pivot = pivot / #records
    self.draft = {
        action = action,
        targets = targets,
        originals = records,
        records = self:CopyAuthoredValue(records),
        pivot = pivot,
        pivotAng = angle_zero,
        values = {},
        bChanged = false,
        guards = guards,
    }
    self:IndexDraftRecords()
    self:CreateDraftGhosts()
    hook.Run("MarauthBuilderEditorDraftChanged")

    return self.draft
end

--- Indexes the objects a local preview stands in for once rather than searching the selection in every viewport. A copy stands in for nothing, so its originals stay on show while it is dragged.
function EDITOR:IndexDraftRecords()
    local draft = self.draft
    if ( !draft ) then
        return
    end

    draft.recordIndex = {}

    if ( draft.action == "duplicate" ) then
        return
    end

    for _, record in ipairs(draft.records) do
        draft.recordIndex[self:Key(record.collection, record.id)] = record
    end
end

--- Creates models only for the selected draft, never every mirrored object. A record with composite geometry is drawn from its parts, so its own model does not need to be loaded.
function EDITOR:CreateDraftGhosts()
    for _, ghost in ipairs(self.ghosts or {}) do
        SafeRemoveEntity(ghost.entity)
    end

    self.ghosts = {}
    for index, record in ipairs(self.draft and self.draft.records or {}) do
        if ( record.collection == "zones" ) then
            continue
        end

        local geometry = self:GetPreviewGeometry(record)
        local parts = geometry and geometry.parts
        if ( !parts ) then
            if ( !isstring(record.model) or record.model == "" or !util.IsValidModel(record.model) ) then
                continue
            end

            parts = { { model = record.model } }
        end

        for partIndex, part in ipairs(parts) do
            local entity = ClientsideModel(part.model, RENDERGROUP_TRANSLUCENT)
            if ( !IsValid(entity) ) then
                continue
            end

            entity:SetNoDraw(true)
            entity:DrawShadow(false)
            entity:SetRenderMode(RENDERMODE_TRANSALPHA)
            entity:SetColor(ColorAlpha(MARAUTH_COLOR_WHITE, 130))
            local appearance = record.appearance or {}
            entity:SetSkin(tonumber(appearance.skin) or 0)
            entity:SetModelScale(tonumber(appearance.scale) or 1, 0)

            for id, value in pairs(appearance.bodygroups or {}) do
                entity:SetBodygroup(tonumber(id) or 0, tonumber(value) or 0)
            end

            if ( isstring(appearance.material) ) then
                entity:SetMaterial(appearance.material)
            end

            if ( isstring(part.sequence) ) then
                entity:ResetSequence(part.sequence)
                entity:SetPlaybackRate(0)
                entity:SetCycle(part.cycle or 0)
            end

            self.ghosts[#self.ghosts + 1] = { index = index, partIndex = geometry and partIndex or nil, entity = entity, scale = tonumber(appearance.scale) or 1, Draw = part.Draw }
        end
    end

    self:UpdateGhosts()
end

--- Updates client models from the current unsaved authored projection.
function EDITOR:UpdateGhosts()
    for _, ghost in ipairs(self.ghosts or {}) do
        local record = self.draft and self.draft.records[ghost.index]
        if ( record and IsValid(ghost.entity) ) then
            local geometry = self:GetPreviewGeometry(record)
            local part = geometry and geometry.parts and geometry.parts[ghost.partIndex]
            ghost.bHidden = part and part.bHidden or false
            ghost.bBonesDirty = true
            local position, angles = record.pos, record.ang or angle_zero
            if ( part ) then
                position, angles = LocalToWorld(part.pos or vector_origin, part.ang or angle_zero, position, angles)
                ghost.entity:SetSkin(part.skin or 0)
            end

            ghost.entity:SetPos(position)
            ghost.entity:SetAngles(angles)
            self:PosePreviewModel(ghost.entity, part and part.bonePositions)

            if ( geometry ) then
                ghost.entity:SetColor(ColorAlpha(geometry.bValid == false and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE, 130))
            end

            local scale = tonumber(record.appearance and record.appearance.scale) or 1
            if ( ghost.scale != scale ) then
                ghost.entity:SetModelScale(scale, 0)
                ghost.scale = scale
            end
        end
    end
end

--- Previews one rigid transform against the gesture's original authored values.
---@param position Vector
---@param angles Angle
function EDITOR:PreviewTransform(position, angles)
    local draft = self.draft
    if ( !draft or draft.bSubmitted ) then
        return
    end

    if ( draft.previewPos and BUILDER:ValuesEqual(draft.previewPos, position) and BUILDER:ValuesEqual(draft.previewAng, angles) ) then
        return
    end

    local bTranslation = BUILDER:ValuesEqual(angles, draft.pivotAng)
    local translation = position - draft.pivot
    draft.localTransforms = draft.localTransforms or {}
    for index, record in ipairs(draft.records) do
        local original = draft.originals[index]
        local pos, ang

        if ( bTranslation ) then
            pos, ang = original.pos + translation, original.ang or angle_zero
        else
            local transform = draft.localTransforms[index]
            if ( !transform ) then
                local localPos, localAng = WorldToLocal(original.pos, original.ang or angle_zero, draft.pivot, draft.pivotAng)
                transform = { pos = localPos, ang = localAng }
                draft.localTransforms[index] = transform
            end

            pos, ang = LocalToWorld(transform.pos, transform.ang, position, angles)
        end

        if ( record.collection == "zones" ) then
            local delta = pos - original.pos
            if ( record.type == "box" ) then
                record.mins = original.mins + delta
                record.maxs = original.maxs + delta
            elseif ( record.type == "sphere" ) then
                record.center = pos
            else
                record.origin = pos
            end

            self:UpdateZoneBounds(record)
        else
            record.pos = pos
            record.ang = ang
            self:InvalidateBounds(record)
        end

        if ( bTranslation ) then
            local mins, maxs = self:GetWorldBounds(original)
            record.editorWorldMins = mins + translation
            record.editorWorldMaxs = maxs + translation
        end
    end

    draft.previewPos, draft.previewAng = position, angles
    draft.values = { pos = position, ang = angles, pivot = draft.pivot, pivotAng = draft.pivotAng }
    draft.bChanged = !BUILDER:ValuesEqual(position, draft.pivot) or !BUILDER:ValuesEqual(angles, draft.pivotAng)
    self:UpdateGhosts()
end

--- Sends a bounded authored action through the builder's authoritative editor endpoint.
---@param action string
---@param values table
---@param targets? table
---@param guards? table Captured relationship versions for this operation.
---@return boolean
---@return string|nil requestID
function EDITOR:SendOperation(action, values, targets, guards)
    if ( !BUILDER:IsBuilding(LocalPlayer()) ) then
        return false
    end

    if ( self.pendingOperation or self.submittedPreview ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.wait_edit_finish"), false)
        end

        return false
    end

    if ( action != "create" and self:GetSupportedOperations(targets)[action] == false ) then
        if ( self.SetStatus ) then
            self:SetStatus(marauth.language:Get("builder.client.operation_unsupported_part"), false)
        end

        return false
    end

    local references = table.Copy(targets or self:GetTargets())
    local inspection = self.inspection
    if ( inspection ) then
        for _, reference in ipairs(references) do
            if ( !reference.guardToken and reference.collection == inspection.collection and reference.id == inspection.id and reference.token == inspection.token ) then
                reference.guardToken = inspection.guardToken
                guards = guards or inspection.guards
            end
        end
    end

    self.operationSerial = (self.operationSerial or 0) + 1
    local requestID = "editor.operation:" .. tostring(self.operationSerial)
    local mins, maxs = self:GetSelectionBounds()
    self.pendingOperation = { id = requestID, action = action, startedAt = RealTime(), mins = mins, maxs = maxs }

    local payload = { requestID = requestID, action = action, targets = references, values = values, guards = guards }

    net.Start("marauth.builder.editor.operation")
        net.WriteTable(payload)
    net.SendToServer()

    return true, requestID
end

--- Applies one completed gesture; cancelled and unchanged gestures send nothing.
---@return boolean
---@return string|nil requestID
function EDITOR:CommitDraft()
    local draft = self.draft
    if ( draft and draft.bSubmitted ) then
        return false
    end

    if ( !draft or !draft.bChanged ) then
        self:CancelDraft()
        return false
    end

    local bSent, requestID = self:SendOperation(draft.action, draft.values, draft.targets, draft.guards)
    if ( bSent ) then
        if ( draft.action == "transform" or draft.action == "update" or draft.action == "align" or draft.action == "duplicate" ) then
            self:RetainSubmittedPreview(draft, requestID)
        else
            self:CancelDraft()
        end
    end

    return bSent, requestID
end

--- Arms a one-shot click on the map itself, for actions that point at something the layout does not own such as a map door. The next left click in any viewport answers it and Escape cancels it.
---@param message string Status line shown while armed.
---@param callback function Receives the trace under the click.
function EDITOR:BeginWorldPick(message, callback)
    self.worldPick = callback
    self:SetStatus(message)
end

--- Drops an armed world pick without calling it back.
function EDITOR:CancelWorldPick()
    self.worldPick = nil
end

--- Answers the armed world pick with the trace under a viewport click.
---@param trace table
function EDITOR:CompleteWorldPick(trace)
    local callback = self.worldPick
    self.worldPick = nil

    if ( isfunction(callback) ) then
        callback(trace)
    end
end

--- Returns the single selected zone component, if the selection is exactly one.
---@return table|nil
function EDITOR:GetSelectedZone()
    local targets = self:GetTargets()

    if ( #targets == 1 and targets[1].collection == "zones" ) then
        return self:GetRecord("zones", targets[1].id)
    end
end

--- Starts a local catalogue placement that commits at the next viewport click.
---@param entry table
function EDITOR:BeginPlacement(entry)
    if ( !istable(entry) or !isstring(entry.type) or self.pendingOperation or self.submittedPreview ) then
        return
    end

    self:CancelDraft()
    local values = self:CopyAuthoredValue(entry.defaults or {})
    values.type = entry.type
    values.catalogId = entry.id
    values.pos = self:SnapVector(self.focus or LocalPlayer():GetEyeTrace().HitPos)
    values.ang = angle_zero

    if ( entry.type == "prefab" ) then
        local prefab = BUILDER.GetPrefab and BUILDER:GetPrefab(entry.definition or entry.id)
        if ( !prefab or !istable(prefab.records) or #prefab.records == 0 ) then
            if ( self.SetStatus ) then
                self:SetStatus(marauth.language:Get("builder.client.prefab_preview_loading"), false)
            end

            return
        end

        local records = {}
        for index, source in ipairs(prefab.records) do
            if ( index > MARAUTH_BUILDER_SELECTION_LIMIT ) then
                break
            end

            local record = self:CopyAuthoredValue(source)
            record.id = "draft." .. index
            record.collection = "placements"
            record.pos = record.pos or vector_origin
            record.ang = record.ang or angle_zero
            records[#records + 1] = record
        end

        self.draft = { action = "create", values = values, targets = {}, originals = records, records = self:CopyAuthoredValue(records), bPlacement = true, bPrefab = true, bChanged = true }
        self:IndexDraftRecords()
        self:UpdatePlacement(values.pos)
        self:CreateDraftGhosts()
        hook.Run("MarauthBuilderEditorDraftChanged")
        return
    end

    local record = {
        id = "draft",
        collection = string.StartWith(entry.type, "zone_") and "zones" or "placements",
        kind = entry.type,
        editorType = entry.type,
        class = entry.class,
        model = entry.model or values.model,
        pos = values.pos,
        ang = values.ang,
        appearance = { scale = tonumber(values.modelScale) or 1 },
    }

    if ( record.collection == "zones" ) then
        record.type = string.sub(entry.type, 6)
        record.radius = tonumber(values.radius) or 128
        record.mins = values.pos - Vector(64, 64, 64)
        record.maxs = values.pos + Vector(64, 64, 64)
        record.center = values.pos
        record.origin = values.pos
        self:UpdateZoneBounds(record)
    end

    self.draft = { action = "create", values = values, targets = {}, originals = { self:CopyAuthoredValue(record) }, records = { record }, bPlacement = true, bChanged = true }
    self:IndexDraftRecords()
    self:UpdatePlacement(values.pos)
    self:CreateDraftGhosts()
    hook.Run("MarauthBuilderEditorDraftChanged")
end

--- Whether a trace looking for a surface to rest something on may stop at an entity: world props and placed objects count, players and NPCs do not.
---@param entity Entity
---@return boolean
function EDITOR.IsSurfaceEntity(entity)
    return !entity:IsPlayer() and !entity:IsNPC()
end

--- Whether surface snapping is on and not bypassed by holding Alt.
---@return boolean
function EDITOR:IsSurfaceSnapActive()
    return self.bSurfaceSnap != false and !input.IsKeyDown(KEY_LALT) and !input.IsKeyDown(KEY_RALT)
end

--- Whether an authored object has real bounds to rest on a surface by: a model or preview geometry. Zones, and markers with no model, keep their origin where it was picked.
---@param record table
---@return boolean
function EDITOR:HasSurfaceBounds(record)
    if ( record.collection == "zones" ) then return false end

    local geometry = self:GetPreviewGeometry(record)
    if ( geometry and isvector(geometry.mins) and isvector(geometry.maxs) ) then return true end

    return isstring(record.model) and record.model != ""
end

--- Returns how far to move a set of authored objects so their bounds rest against the surface through `point` facing `normal`, rather than their origins sitting on it and their models sinking in. Zero when none of them has real bounds.
---@param records table
---@param point Vector A point on the surface.
---@param normal Vector The surface normal.
---@return Vector offset
function EDITOR:GetSurfaceOffset(records, point, normal)
    local nearest

    for _, record in ipairs(records) do
        if ( self:HasSurfaceBounds(record) ) then
            for _, corner in ipairs(self:GetCorners(record)) do
                local distance = (corner - point):Dot(normal)
                nearest = nearest and math.min(nearest, distance) or distance
            end
        end
    end

    if ( !nearest ) then return Vector(0, 0, 0) end

    return normal * -nearest
end

--- Moves a placement draft's records by `offset` and keeps the values the server receives in step.
---@param draft table
---@param offset Vector
function EDITOR:OffsetPlacement(draft, offset)
    for _, record in ipairs(draft.records) do
        record.pos = record.pos + offset
        self:InvalidateBounds(record)
    end

    draft.values.pos = draft.values.pos + offset
end

--- Places a catalogue draft at a locally picked world position. With a surface normal and surface snapping on, the draft is moved along the normal until its bounds rest on the surface. Grid snapping then only applies across the surface, because the resting height is measured from the picked point before it is rounded.
---@param position Vector
---@param angles? Angle
---@param bAttached? boolean
---@param normal? Vector Normal of the surface `position` was picked on.
function EDITOR:UpdatePlacement(position, angles, bAttached, normal)
    local draft = self.draft
    if ( !draft or !draft.bPlacement or draft.bBoundsPreview or draft.bSubmitted ) then
        return
    end

    local surface = isvector(normal) and self:IsSurfaceSnapActive() and position or nil
    local height = surface and surface:Dot(normal) or nil

    if ( !bAttached ) then
        position = self:SnapVector(position)
    end

    local bSameSurface = draft.placementHeight == height and ( !surface or BUILDER:ValuesEqual(normal, draft.placementNormal) )
    if ( bSameSurface and draft.placementPos and BUILDER:ValuesEqual(position, draft.placementPos) and ( !angles or BUILDER:ValuesEqual(angles, draft.placementAng) ) and draft.bDoorSnap == bAttached ) then
        return
    end

    draft.placementPos = position
    draft.placementAng = angles
    draft.placementHeight = height
    draft.placementNormal = normal
    draft.bDoorSnap = bAttached

    if ( draft.bPrefab ) then
        draft.values.pos = position

        for index, record in ipairs(draft.records) do
            local original = draft.originals[index]
            record.pos, record.ang = LocalToWorld(original.pos, original.ang, position, draft.values.ang or angle_zero)
            self:InvalidateBounds(record)
        end

        if ( surface ) then
            self:OffsetPlacement(draft, self:GetSurfaceOffset(draft.records, surface, normal))
        end

        self:UpdateGhosts()
        return
    end

    local record = draft.records[1]
    local delta = position - record.pos
    record.pos = position
    record.ang = angles or record.ang
    self:InvalidateBounds(record)
    draft.values.pos = position
    draft.values.ang = record.ang

    if ( record.collection == "zones" ) then
        record.mins = record.mins + delta
        record.maxs = record.maxs + delta
        record.center = position
        record.origin = position
        self:UpdateZoneBounds(record)

        if ( record.type == "box" ) then
            draft.values.mins = record.mins
            draft.values.maxs = record.maxs
        elseif ( record.type == "sphere" ) then
            draft.values.center = position
            draft.values.radius = record.radius
        else
            draft.values.origin = position
            draft.values.radius = record.radius
        end
    elseif ( surface ) then
        self:OffsetPlacement(draft, self:GetSurfaceOffset(draft.records, surface, normal))
    end

    self:UpdateGhosts()
end

-- Units below the selection a drop looks for a surface to land on.
local SURFACE_DROP_DISTANCE = 4096

-- Units the dropped footprint is drawn in on each side, so a selection standing flush against a wall or another object is not caught on it.
local SURFACE_DROP_INSET = 1

--- Finds the first world or prop surface below any part of a box, looking through some entities. A box that starts inside something, such as one sunk into a wall, is traced from its middle alone.
---@param mins Vector
---@param maxs Vector
---@param filter fun(entity: Entity): boolean
---@return table trace
function EDITOR:TraceDrop(mins, maxs, filter)
    local halfX, halfY = (maxs.x - mins.x) / 2, (maxs.y - mins.y) / 2
    halfX = math.max(halfX - SURFACE_DROP_INSET, halfX / 2)
    halfY = math.max(halfY - SURFACE_DROP_INSET, halfY / 2)

    local start = Vector((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z)
    local data = {
        start = start,
        endpos = start - Vector(0, 0, SURFACE_DROP_DISTANCE),
        mins = Vector(-halfX, -halfY, 0),
        maxs = Vector(halfX, halfY, 0),
        mask = MASK_SOLID,
        filter = filter,
    }

    local trace = util.TraceHull(data)

    return trace.StartSolid and util.TraceLine(data) or trace
end

--- Lowers the selection as one undoable move until its lowest point rests on the first world or prop surface under any part of its footprint. The selection's own entities are looked through. Returns false with a reason when there is nothing to drop or nothing below.
---@return boolean bDropped
---@return string|nil reason
function EDITOR:DropSelectionToSurface()
    local draft = self:BeginDraft("transform")
    if ( !draft ) then return false, marauth.language:Get("builder.client.drop_select_first") end

    local ids = {}
    for _, record in ipairs(draft.records) do
        ids[record.id] = true
    end

    local mins, maxs = self:GetRecordsBounds(draft.records)
    if ( !mins ) then
        self:CancelDraft()
        return false, marauth.language:Get("builder.client.drop_no_bounds")
    end

    local trace = self:TraceDrop(mins, maxs, function(entity)
        return self.IsSurfaceEntity(entity) and !ids[entity:GetNW2String("builder.id", "")]
    end)

    if ( !trace.Hit or trace.StartSolid ) then
        self:CancelDraft()
        return false, marauth.language:Get("builder.client.drop_no_surface")
    end

    local drop = trace.HitPos.z - mins.z
    if ( math.abs(drop) < 0.01 ) then
        self:CancelDraft()
        return false, marauth.language:Get("builder.client.drop_already_resting")
    end

    local pivot = draft.pivot
    self:PreviewTransform(Vector(pivot.x, pivot.y, pivot.z + drop), draft.pivotAng)
    self:CommitDraft()

    return true
end

--- Checks that room and numeric bounds previews affect exactly one editable box component.
---@return boolean
---@return string|nil
function EDITOR:CanPreviewZoneBox()
    local client = LocalPlayer()
    if ( !BUILDER:IsBuilding(client) or !isfunction(client.HasPrivilege) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_ZONES) ) then
        return false, marauth.language:Get("builder.client.zone_permission_required")
    end

    if ( self.pendingOperation or self.submittedPreview ) then
        return false, marauth.language:Get("builder.client.wait_edit_finish")
    end

    local draft = self.draft
    if ( draft and draft.action == "create" ) then
        local record = draft.records[1]
        if ( #draft.records == 1 and record.collection == "zones" and record.type == "box" ) then
            return true
        end

        return false, marauth.language:Get("builder.client.choose_box_room")
    end

    local targets = self:GetTargets()
    if ( #targets != 1 or targets[1].collection != "zones" ) then
        return false, marauth.language:Get("builder.client.select_box_component")
    end

    local record = self:GetRecord("zones", targets[1].id)
    if ( !record or record.type != "box" or record.error ) then
        return false, marauth.language:Get("builder.client.choose_available_box")
    end

    if ( self:GetSupportedOperations(targets).update == false or !self:GetSupportedTools().resize ) then
        return false, marauth.language:Get("builder.client.box_bounds_unsupported")
    end

    if ( record.protected and record.owner != client:SteamID64() ) then
        return false, marauth.language:Get("builder.client.box_protected", record.protectorName or "@builder.client.another_builder")
    end

    return true
end

--- Previews axis-aligned box geometry without changing linked components or sending an operation.
---@param mins Vector
---@param maxs Vector
---@return boolean
---@return string|nil
function EDITOR:PreviewZoneBounds(mins, maxs)
    local bAllowed, reason = self:CanPreviewZoneBox()
    if ( !bAllowed ) then
        return false, reason
    end

    if ( !isvector(mins) or !isvector(maxs) ) then
        return false, marauth.language:Get("builder.client.enter_both_bounds")
    end

    for _, axis in ipairs(AXES) do
        if ( mins[axis] != mins[axis] or maxs[axis] != maxs[axis] or math.abs(mins[axis]) == math.huge or math.abs(maxs[axis]) == math.huge or mins[axis] >= maxs[axis] ) then
            return false, marauth.language:Get("builder.client.bounds_order")
        end
    end

    local draft = self.draft
    local targets = self:GetTargets()
    if ( !draft or draft.action != "create" and (#draft.targets != 1 or draft.targets[1].collection != "zones" or draft.targets[1].id != targets[1].id) ) then
        draft = self:BeginDraft("update")
    end

    if ( !draft ) then
        return false, marauth.language:Get("builder.client.choose_box_bounds")
    end

    local record = draft.records[1]
    record.mins = Vector(mins.x, mins.y, mins.z)
    record.maxs = Vector(maxs.x, maxs.y, maxs.z)
    self:UpdateZoneBounds(record)
    draft.bBoundsPreview = true

    if ( draft.action == "create" ) then
        draft.values.mins, draft.values.maxs = record.mins, record.maxs
        draft.values.pos = record.pos
        draft.bChanged = true
    else
        draft.action = "update"
        draft.values = { mins = record.mins, maxs = record.maxs }
        draft.bChanged = !BUILDER:ValuesEqual(record.mins, draft.originals[1].mins) or !BUILDER:ValuesEqual(record.maxs, draft.originals[1].maxs)
    end

    self:IndexDraftRecords()
    hook.Run("MarauthBuilderEditorDraftChanged")

    return true
end

--- Measures how far the room reaches from a point along one axis, ignoring stray hits on trim and furniture.
---@param geometry table The zone editor, which owns the room traces.
---@param origin Vector
---@param axis string
---@param sign number
---@param fallback number Distance to use when nothing is hit.
---@return number
local function MeasureRoom(geometry, origin, axis, sign, fallback)
    local direction = Vector(0, 0, 0)
    direction[axis] = sign
    local distances = geometry:CollectRoomGuessDistances(origin, direction, LocalPlayer())
    table.sort(distances)

    return #distances > 0 and distances[math.Clamp(math.floor((#distances - 1) * 0.35) + 1, 1, #distances)] or fallback
end

--- Fits a local box preview to brush traces around a point, by default the editor camera, without using the character's position.
---@param point? Vector
---@return boolean
---@return string|nil
function EDITOR:PreviewRoomBounds(point)
    local bAllowed, reason = self:CanPreviewZoneBox()
    if ( !bAllowed ) then
        return false, reason
    end

    local geometry = marauth.zone and marauth.zone.editor
    if ( !geometry or !isfunction(geometry.CollectRoomGuessDistances) or !isfunction(geometry.GetDefaultBoxExtent) or !self.camera or !isvector(self.camera.pos) ) then
        return false, marauth.language:Get("builder.client.room_helpers_loading")
    end

    local origin = point or self.camera.pos
    local extent = geometry:GetDefaultBoxExtent()
    local mins, maxs = Vector(origin.x, origin.y, origin.z), Vector(origin.x, origin.y, origin.z)
    for _, axis in ipairs(AXES) do
        for _, sign in ipairs({ -1, 1 }) do
            local corner = sign < 0 and mins or maxs
            corner[axis] = self:SnapNumber(origin[axis] + sign * MeasureRoom(geometry, origin, axis, sign, extent))
        end
    end

    return self:PreviewZoneBounds(mins, maxs)
end

--- Returns the zone template the Zone tool is drawing with, which starts as a plain box.
---@return table
function EDITOR:GetZoneEntry()
    return self.zoneEntry or ZONE_ENTRY
end

--- Returns the zone being drawn with the Zone tool, if there is one.
---@return table|nil
function EDITOR:GetZoneShape()
    local draft = self.draft

    return draft and draft.bShape and draft.records[1] or nil
end

--- Starts a new box zone preview with the chosen template, leaving it open for its handles to be dragged.
---@param apply function Called once the draft exists, and returns whether a shape was set and any reason it was not.
---@return boolean
function EDITOR:BeginZoneDraft(apply)
    self:BeginPlacement(self:GetZoneEntry())
    local draft = self.draft

    if ( !draft ) then
        return false
    end

    local bPreviewed, reason = apply()

    if ( !bPreviewed ) then
        self:CancelDraft()
        self:SetStatus(reason or marauth.language:Get("builder.client.zone_draw_failed"), false)
        return false
    end

    draft.bShape = true
    self:SetStatus(marauth.language:Get("builder.client.zone_drag_handles"), true)

    return true
end

--- Draws a zone from a box the builder dragged out.
---@param mins Vector
---@param maxs Vector
---@return boolean
function EDITOR:DrawZone(mins, maxs)
    self.lastZoneMins, self.lastZoneMaxs = mins, maxs

    return self:BeginZoneDraft(function()
        return self:PreviewZoneBounds(mins, maxs)
    end)
end

--- Fits a zone to the room around a point, for the Zone tool's single click.
---@param point Vector
---@return boolean
function EDITOR:FitZoneAt(point)
    return self:BeginZoneDraft(function()
        return self:PreviewRoomBounds(point)
    end)
end

--- Works out how far a dragged zone should reach along the axis the view looks down: floor to ceiling where the room can be measured, otherwise the depth of the last zone drawn.
---@param axis string
---@param point Vector A point inside the room, level with the editor camera.
---@return number low
---@return number high
function EDITOR:GetZoneDepth(axis, point)
    local geometry = marauth.zone and marauth.zone.editor
    local previousLow = self.lastZoneMins and self.lastZoneMins[axis] or point[axis] - ZONE_FALLBACK_DEPTH
    local previousHigh = self.lastZoneMaxs and self.lastZoneMaxs[axis] or point[axis] + ZONE_FALLBACK_DEPTH

    if ( !geometry or !isfunction(geometry.CollectRoomGuessDistances) ) then
        return previousLow, previousHigh
    end

    local low = MeasureRoom(geometry, point, axis, -1, point[axis] - previousLow)
    local high = MeasureRoom(geometry, point, axis, 1, previousHigh - point[axis])

    return self:SnapNumber(point[axis] - low), self:SnapNumber(point[axis] + high)
end

--- Frames the authored selection in the requested viewport family.
---@param viewMode? string all, ortho, or perspective
function EDITOR:FrameSelection(viewMode)
    local targets = self:GetTargets()
    if ( #targets == 0 ) then
        return
    end

    local mins = Vector(math.huge, math.huge, math.huge)
    local maxs = Vector(-math.huge, -math.huge, -math.huge)
    for _, target in ipairs(targets) do
        local low, high = self:GetWorldBounds(self:GetRecord(target.collection, target.id))
        for _, axis in ipairs(AXES) do
            mins[axis] = math.min(mins[axis], low[axis])
            maxs[axis] = math.max(maxs[axis], high[axis])
        end
    end

    local focus = (mins + maxs) * 0.5
    local radius = math.max((maxs - mins):Length() * 0.5, 32)
    if ( viewMode != "ortho" ) then
        self:FlyCameraTo(focus - self.camera.ang:Forward() * radius * 2.5)
    end

    if ( viewMode != "perspective" ) then
        self:FlyViewsTo(focus, math.Clamp(radius / 100, 0.125, 256))
    end
end

--- Previews positional alignment against the first selected reference object.
---@param axis string
---@param mode string
function EDITOR:PreviewAlignment(axis, mode)
    if ( !({ x = true, y = true, z = true })[axis] or !({ origin = true, min = true, max = true, center = true })[mode] ) then
        return
    end

    local draft = self:BeginDraft("align")
    if ( !draft ) then
        return
    end

    local reference = draft.originals[1]
    local refMin, refMax = self:GetWorldBounds(reference)
    local referenceValue = mode == "origin" and reference.pos[axis] or mode == "min" and refMin[axis] or mode == "max" and refMax[axis] or (refMin[axis] + refMax[axis]) * 0.5
    for i = 2, #draft.records do
        local record = draft.records[i]
        local low, high = self:GetWorldBounds(record)
        local value = mode == "origin" and record.pos[axis] or mode == "min" and low[axis] or mode == "max" and high[axis] or (low[axis] + high[axis]) * 0.5
        local delta = Vector(0, 0, 0)
        delta[axis] = referenceValue - value
        record.pos = record.pos + delta
        self:InvalidateBounds(record)

        if ( record.collection == "zones" ) then
            if ( record.type == "box" ) then
                record.mins = record.mins + delta
                record.maxs = record.maxs + delta
            elseif ( record.type == "sphere" ) then
                record.center = record.pos
            else
                record.origin = record.pos
            end

            self:UpdateZoneBounds(record)
        end

        draft.bChanged = draft.bChanged or delta:LengthSqr() > 0
    end

    draft.values = { reference = draft.targets[1], axis = axis, mode = mode }
    self:UpdateGhosts()
end

for _, definition in pairs(VISIBILITY_TYPES) do
    marauth.option:Add(definition.option, "boolean", true, {
        networked = false,
        privilege = MARAUTH_PRIV_EDIT_BUILDER,
        category = "@builder.shared.category.build_mode",
        name = definition.name,
        OnChanged = function()
            EDITOR:RefreshVisibility()
        end,
    })
end

for _, definition in pairs(PERSPECTIVE_BOUNDS_TYPES) do
    marauth.option:Add(definition.option, "boolean", true, {
        networked = false,
        privilege = MARAUTH_PRIV_EDIT_BUILDER,
        category = "@builder.shared.category.build_mode",
        name = definition.name,
    })
end

EDITOR:RefreshVisibility()

hook.Add("Think", "marauth.builder.editor.submitted_preview", function()
    EDITOR:ThinkSubmittedPreview()
end)

hook.Add("OnBuilderSessionUpdated", "marauth.builder.editor.submitted_preview", function()
    EDITOR:ThinkSubmittedPreview()
end)
