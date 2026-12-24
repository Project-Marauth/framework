--[[
    Parallax Framework
    Copyright (c) 2025-2026 Parallax Framework Contributors

    This file is part of the Parallax Framework and is licensed under the MIT License.
    You may use, copy, modify, merge, publish, distribute, and sublicense this file
    under the terms of the LICENSE file included with this project.

    Attribution is required. If you use or modify this file, you must retain this notice.
]]

if ( SERVER ) then
    return
end

marauth.zone = marauth.zone or {}
marauth.zone.editor = marauth.zone.editor or {}

local editor = marauth.zone.editor

editor.active = editor.active or false
editor.contextOpen = editor.contextOpen or false
editor.contextToggled = editor.contextToggled or false
editor.contextPressTime = editor.contextPressTime or 0
editor.contextSkipRelease = editor.contextSkipRelease or false
editor.contextToggleWindow = editor.contextToggleWindow or 0.25
editor.selectedId = editor.selectedId or nil
editor.lookTargetId = editor.lookTargetId or nil
editor.draft = editor.draft or nil
editor.dirty = editor.dirty or false
editor.panel = editor.panel or nil
editor.drawDistance = editor.drawDistance or 6000
editor.drawDistanceSqr = editor.drawDistanceSqr or (editor.drawDistance * editor.drawDistance)
editor.zoneRows = editor.zoneRows or {}
editor.gridSnapEnabled = editor.gridSnapEnabled or false
editor.gridSnapSize = editor.gridSnapSize or 16
editor.gridSnapMin = editor.gridSnapMin or 1
editor.gridSnapMax = editor.gridSnapMax or 256

local function GetClient()
    return marauth.client or LocalPlayer()
end

local function Notify(text, notificationType)
    local client = GetClient()
    if ( marauth.util:IsValidPlayer(client) ) then
        client:Notify(text, notificationType == "error" and MARAUTH_TYPE_ALERT or MARAUTH_TYPE_TIP)
    end
end

local ROOM_GUESS_TRACE_DISTANCE = 4096
local ROOM_GUESS_MASK = MASK_PLAYERSOLID_BRUSHONLY or MASK_SOLID_BRUSHONLY or MASK_SOLID
local ROOM_GUESS_SAMPLES = {
    x = {
        vector_origin,
        Vector(0, 18, 0),
        Vector(0, -18, 0),
        Vector(0, 0, 28),
        Vector(0, 0, -28),
        Vector(0, 18, 28),
        Vector(0, -18, 28),
        Vector(0, 18, -28),
        Vector(0, -18, -28),
    },
    y = {
        vector_origin,
        Vector(18, 0, 0),
        Vector(-18, 0, 0),
        Vector(0, 0, 28),
        Vector(0, 0, -28),
        Vector(18, 0, 28),
        Vector(-18, 0, 28),
        Vector(18, 0, -28),
        Vector(-18, 0, -28),
    },
    z = {
        vector_origin,
        Vector(18, 0, 0),
        Vector(-18, 0, 0),
        Vector(0, 18, 0),
        Vector(0, -18, 0),
        Vector(18, 18, 0),
        Vector(-18, 18, 0),
        Vector(18, -18, 0),
        Vector(-18, -18, 0),
    },
}

local function GetRoomGuessSampleKey(direction)
    if ( direction.x != 0 ) then
        return "x"
    end

    if ( direction.y != 0 ) then
        return "y"
    end

    return "z"
end

local function ResolveRoomGuessDistance(distances, fallback)
    if ( #distances < 1 ) then
        return fallback
    end

    table.sort(distances)

    if ( #distances == 1 ) then
        return distances[1]
    end

    local index = math.Clamp(math.floor((#distances - 1) * 0.35) + 1, 1, #distances)

    return distances[index]
end

function editor:IsOpen()
    return self.active == true
end

function editor:GetSelectedZone()
    if ( !self.selectedId ) then
        return nil
    end

    return marauth.zone:Get(self.selectedId)
end

function editor:GetDraft()
    return self.draft
end

function editor:IsDirty()
    return self.dirty == true
end

function editor:MarkDirty()
    self.dirty = true
    self:RefreshPanel()
end

function editor:ClearDirty()
    self.dirty = false
    self:RefreshPanel()
end

function editor:IsGridSnapEnabled()
    return self.gridSnapEnabled == true
end

function editor:NormalizeGridSnapSize(size)
    size = math.Clamp(math.Round(tonumber(size) or 16), self.gridSnapMin, self.gridSnapMax)

    local best = math.max(self.gridSnapMin, 1)
    local bestDistance = math.abs(size - best)
    local value = best

    while ( value <= self.gridSnapMax ) do
        local distance = math.abs(size - value)
        if ( distance <= bestDistance ) then
            best = value
            bestDistance = distance
        end

        if ( value >= self.gridSnapMax ) then
            break
        end

        value = math.min(value * 2, self.gridSnapMax)
    end

    return best
end

function editor:GetGridSnapSize()
    return self:NormalizeGridSnapSize(self.gridSnapSize)
end

function editor:SetGridSnapEnabled(enabled)
    enabled = enabled == true
    if ( self.gridSnapEnabled == enabled ) then
        return
    end

    self.gridSnapEnabled = enabled
    self:RefreshPanel()
end

function editor:ToggleGridSnap()
    self:SetGridSnapEnabled(!self:IsGridSnapEnabled())
end

function editor:SetGridSnapSize(size)
    size = self:NormalizeGridSnapSize(size)
    if ( self.gridSnapSize == size ) then
        return
    end

    self.gridSnapSize = size
    self:RefreshPanel()
end

function editor:StepGridSnapSize(direction)
    direction = tonumber(direction) or 0
    if ( direction == 0 ) then
        return
    end

    local current = self:GetGridSnapSize()
    local nextSize = current

    if ( direction > 0 ) then
        nextSize = math.min(current * 2, self.gridSnapMax)
    else
        nextSize = math.max(math.floor(current / 2), self.gridSnapMin)
    end

    self:SetGridSnapSize(nextSize)
end

function editor:SnapNumber(value, force)
    value = tonumber(value)
    if ( !isnumber(value) ) then
        return value
    end

    if ( !force and !self:IsGridSnapEnabled() ) then
        return math.Round(value, 2)
    end

    local step = self:GetGridSnapSize()

    return math.Round(math.Round(value / step) * step, 2)
end

function editor:SnapVector(value, force)
    if ( !isvector(value) ) then
        return value
    end

    if ( !force and !self:IsGridSnapEnabled() ) then
        return value
    end

    return Vector(
        self:SnapNumber(value.x, true),
        self:SnapNumber(value.y, true),
        self:SnapNumber(value.z, true)
    )
end

local function VectorsDiffer(a, b)
    if ( !isvector(a) or !isvector(b) ) then
        return a != b
    end

    return a.x != b.x or a.y != b.y or a.z != b.z
end

function editor:SnapDraftToGrid()
    local draft = self.draft
    if ( !istable(draft) ) then
        return
    end

    local changed = false

    if ( draft.type == "box" ) then
        local snappedA = self:SnapVector(draft.cornerA or draft.mins, true)
        local snappedB = self:SnapVector(draft.cornerB or draft.maxs, true)

        if ( isvector(snappedA) and VectorsDiffer(draft.cornerA or draft.mins, snappedA) ) then
            draft.cornerA = snappedA
            changed = true
        end

        if ( isvector(snappedB) and VectorsDiffer(draft.cornerB or draft.maxs, snappedB) ) then
            draft.cornerB = snappedB
            changed = true
        end

        self:SyncBoxGeometry()
    elseif ( draft.type == "sphere" ) then
        local snappedCenter = self:SnapVector(draft.center, true)
        local snappedRadius = self:SnapNumber(draft.radius, true)

        if ( isvector(snappedCenter) and VectorsDiffer(draft.center, snappedCenter) ) then
            draft.center = snappedCenter
            changed = true
        end

        if ( snappedRadius != nil ) then
            snappedRadius = math.Clamp(snappedRadius, 1, self:GetMaxRadius())
            if ( tonumber(draft.radius) != snappedRadius ) then
                draft.radius = snappedRadius
                changed = true
            end
        end
    elseif ( draft.type == "pvs" or draft.type == "trace" ) then
        local snappedOrigin = self:SnapVector(draft.origin, true)
        local snappedRadius = self:SnapNumber(draft.radius, true)

        if ( isvector(snappedOrigin) and VectorsDiffer(draft.origin, snappedOrigin) ) then
            draft.origin = snappedOrigin
            changed = true
        end

        if ( snappedRadius != nil ) then
            snappedRadius = math.Clamp(snappedRadius, 0, self:GetMaxRadius())
            if ( tonumber(draft.radius) != snappedRadius ) then
                draft.radius = snappedRadius
                changed = true
            end
        end
    end

    if ( changed ) then
        self:MarkDirty()
    else
        self:RefreshPanel()
    end
end

function editor:CollectRoomGuessDistances(origin, direction, filterEntity)
    local distances = {}
    local samples = ROOM_GUESS_SAMPLES[GetRoomGuessSampleKey(direction)] or ROOM_GUESS_SAMPLES.x

    for i = 1, #samples do
        local startPos = origin + samples[i]
        local trace = util.TraceLine({
            start = startPos,
            endpos = startPos + direction * ROOM_GUESS_TRACE_DISTANCE,
            filter = filterEntity,
            mask = ROOM_GUESS_MASK
        })

        if ( trace.Hit and !trace.StartSolid and isvector(trace.HitPos) ) then
            local distance = math.abs((trace.HitPos - startPos):Dot(direction))
            if ( distance > 1 ) then
                distances[#distances + 1] = distance
            end
        end
    end

    return distances
end

function editor:GuessBoxFromRoom()
    if ( !istable(self.draft) or self.draft.type != "box" ) then
        return
    end

    local client = GetClient()
    if ( !marauth.util:IsValidPlayer(client) ) then
        return
    end

    local origin = client:WorldSpaceCenter()
    local extent = self:GetDefaultBoxExtent()
    local positiveX = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(1, 0, 0), client), extent)
    local negativeX = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(-1, 0, 0), client), extent)
    local positiveY = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(0, 1, 0), client), extent)
    local negativeY = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(0, -1, 0), client), extent)
    local positiveZ = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(0, 0, 1), client), extent)
    local negativeZ = ResolveRoomGuessDistance(self:CollectRoomGuessDistances(origin, Vector(0, 0, -1), client), extent)

    self.draft.cornerA = self:SnapVector(Vector(
        origin.x - negativeX,
        origin.y - negativeY,
        origin.z - negativeZ
    ))
    self.draft.cornerB = self:SnapVector(Vector(
        origin.x + positiveX,
        origin.y + positiveY,
        origin.z + positiveZ
    ))
    self:SyncBoxGeometry()
    self:MarkDirty()
end

function editor:RefreshPanel()
    if ( IsValid(self.panel) and self.panel.RefreshContents ) then
        self.panel:RefreshContents()
    end
end

function editor:UpdatePanelInputState()
    if ( !IsValid(self.panel) ) then
        return
    end

    local enabled = self.active and self.contextOpen

    if ( enabled ) then
        self.panel:MakePopup()
        self.panel:MoveToFront()
        self.panel:SetKeyboardInputEnabled(false)
    end

    self.panel:SetMouseInputEnabled(enabled)
    self.panel:SetKeyboardInputEnabled(false)

    if ( self.panel.UpdateContextState ) then
        self.panel:UpdateContextState(enabled)
    end
end

function editor:EnsurePanel()
    if ( !self.active ) then
        return nil
    end

    if ( IsValid(self.panel) ) then
        self:UpdatePanelInputState()
        self:RefreshPanel()
        return self.panel
    end

    self.panel = vgui.Create("marauth.zone.editor")
    self:UpdatePanelInputState()
    self:RefreshPanel()

    return self.panel
end

function editor:RemovePanel()
    if ( IsValid(self.panel) ) then
        self.panel.bSilentClose = true
        self.panel:Remove()
    end

    self.panel = nil
end

function editor:Close()
    self.active = false
    self.contextOpen = false
    self.contextToggled = false
    self.contextSkipRelease = false
    self.lookTargetId = nil
    self.selectedId = nil
    self.draft = nil
    self.dirty = false

    for panel in pairs(self.dialogs or {}) do
        if ( IsValid(panel) ) then
            panel:Remove()
        end
    end

    self.dialogs = {}

    gui.EnableScreenClicker(false)

    self:RemovePanel()
end

function editor:Open()
    if ( !self:CanUse(GetClient()) ) then
        Notify("@zones.error.builder", "error")
        return
    end

    self.active = true
    self.contextOpen = false
    self.contextToggled = false
    self.contextSkipRelease = false
    self:EnsurePanel()
    self:RefreshPanel()
    self:SetContextOpen(true)

    net.Start("marauth.zone.requestSync")
    net.SendToServer()
end

function editor:HandleStatePayload(payload)
    if ( !istable(payload) ) then
        return
    end

    if ( payload.active == true ) then
        self:Open()
        return
    end

    self:Close()
end

function editor:SetContextOpen(enabled)
    enabled = enabled == true

    if ( !enabled ) then
        self.contextToggled = false
    end

    if ( self.contextOpen == enabled ) then
        self:UpdatePanelInputState()
        return
    end

    self.contextOpen = enabled
    gui.EnableScreenClicker(enabled)
    self:UpdatePanelInputState()
end

--- Handles the context menu bind while the editor is active: holding works as before, but a quick tap latches the cursor open until the key is pressed again (spawnmenu-style toggle, open only).
---@realm client
---@param pressed boolean Whether the bind was pressed (true) or released (false).
function editor:HandleContextBind(pressed)
    if ( pressed ) then
        if ( self.contextToggled ) then
            self.contextSkipRelease = true
            self:SetContextOpen(false)
            return
        end

        self.contextSkipRelease = false
        self.contextPressTime = RealTime()
        self:SetContextOpen(true)
        return
    end

    if ( self.contextSkipRelease ) then
        self.contextSkipRelease = false
        return
    end

    if ( !self.contextOpen ) then
        return
    end

    if ( RealTime() - self.contextPressTime <= self.contextToggleWindow ) then
        self.contextToggled = true
        return
    end

    self:SetContextOpen(false)
end

function editor:ConfirmDiscard(callback)
    if ( !self:IsDirty() ) then
        if ( isfunction(callback) ) then
            callback()
        end

        return
    end

    self:Query(
        marauth.language:Get("zones.editor.unsaved.body"),
        marauth.language:Get("zones.editor.title"),
        marauth.language:Get("zones.editor.unsaved.discard"),
        function()
            if ( isfunction(callback) ) then
                callback()
            end
        end,
        marauth.language:Get("zones.common.cancel")
    )
end

function editor:GetZones()
    local zones = {}

    for _, zone in pairs(marauth.zone.stored or {}) do
        zones[#zones + 1] = zone
    end

    table.sort(zones, function(a, b)
        if ( a.id == b.id ) then
            return string.lower(a.name or "") < string.lower(b.name or "")
        end

        return a.id < b.id
    end)

    return zones
end

function editor:GetCapturePosition(source)
    local client = GetClient()
    if ( !marauth.util:IsValidPlayer(client) ) then
        return nil
    end

    if ( source == "player" ) then
        return client:WorldSpaceCenter()
    end

    local trace = client:GetEyeTrace()
    if ( trace and isvector(trace.HitPos) ) then
        return trace.HitPos
    end

    return client:EyePos() + client:GetAimVector() * 256
end

function editor:GetPlacementOrigin()
    local origin = self:GetCapturePosition("look")

    if ( !isvector(origin) ) then
        origin = self:GetCapturePosition("player")
    end

    return self:SnapVector(origin or vector_origin) or vector_origin
end

function editor:CreateDraft(typeName)
    local draft = self:BuildEmptyDraft(typeName)
    local origin = self:GetPlacementOrigin()

    if ( draft.type == "box" ) then
        local extent = self:GetDefaultBoxExtent()
        draft.cornerA = self:SnapVector(origin - Vector(extent, extent, extent))
        draft.cornerB = self:SnapVector(origin + Vector(extent, extent, extent))
        draft.mins, draft.maxs = self:NormalizeBoxCorners(draft.cornerA, draft.cornerB)
    elseif ( draft.type == "sphere" ) then
        draft.center = origin
    elseif ( draft.type == "pvs" or draft.type == "trace" ) then
        draft.origin = origin
    end

    return draft
end

function editor:BuildPreviewZone()
    local draft = self.draft
    if ( !istable(draft) ) then
        return nil
    end

    local preview = self:CopyZone(draft) or table.Copy(draft)
    preview.id = preview.id or -1
    preview.source = "runtime"

    if ( preview.type == "box" ) then
        preview.mins, preview.maxs = self:NormalizeBoxCorners(preview.cornerA or preview.mins, preview.cornerB or preview.maxs)
    end

    return preview
end

function editor:LoadZone(zoneId, skipConfirm)
    local function apply()
        local zone = marauth.zone:Get(zoneId)
        if ( !zone ) then
            Notify("@zones.editor.missing", "error")
            return
        end

        self.selectedId = zone.id
        self.draft = self:CopyZone(zone)
        self.dirty = false
        self:RefreshPanel()
    end

    if ( skipConfirm == true ) then
        apply()
        return
    end

    self:ConfirmDiscard(apply)
end

function editor:BeginNew(typeName, skipConfirm)
    local function apply()
        self.selectedId = nil
        self.draft = self:CreateDraft(typeName)
        self.dirty = false
        self:RefreshPanel()
    end

    if ( skipConfirm == true ) then
        apply()
        return
    end

    self:ConfirmDiscard(apply)
end

function editor:SyncBoxGeometry()
    if ( !istable(self.draft) or self.draft.type != "box" ) then
        return
    end

    self.draft.mins, self.draft.maxs = self:NormalizeBoxCorners(self.draft.cornerA or self.draft.mins, self.draft.cornerB or self.draft.maxs)
end

function editor:GetDraftAnchor()
    local draft = self:BuildPreviewZone()
    return draft and self:GetZoneAnchor(draft) or nil
end

function editor:SetDraftType(typeName)
    typeName = self:NormalizeType(typeName)
    if ( !typeName ) then
        return
    end

    if ( !istable(self.draft) ) then
        self:BeginNew(typeName, true)
        return
    end

    if ( self.draft.type == typeName ) then
        return
    end

    local anchor = self:SnapVector(self:GetDraftAnchor() or self:GetPlacementOrigin())
    local nextDraft = self:BuildEmptyDraft(typeName)

    nextDraft.id = self.draft.id
    nextDraft.revision = self.draft.revision
    nextDraft._editToken = self.draft._editToken
    nextDraft.layer = self.draft.layer
    nextDraft.name = self.draft.name
    nextDraft.priority = self.draft.priority
    nextDraft.flags = table.Copy(self.draft.flags or {})
    nextDraft.data = table.Copy(self.draft.data or {})

    if ( typeName == "box" ) then
        local extent = self:GetDefaultBoxExtent()
        nextDraft.cornerA = self:SnapVector(anchor - Vector(extent, extent, extent))
        nextDraft.cornerB = self:SnapVector(anchor + Vector(extent, extent, extent))
        nextDraft.mins, nextDraft.maxs = self:NormalizeBoxCorners(nextDraft.cornerA, nextDraft.cornerB)
    elseif ( typeName == "sphere" ) then
        nextDraft.center = anchor
        nextDraft.radius = self:SnapNumber(self.draft.radius or self:GetDefaultRadius())
    elseif ( typeName == "pvs" or typeName == "trace" ) then
        nextDraft.origin = anchor
        nextDraft.radius = self:SnapNumber(self.draft.radius or self:GetDefaultRadius())
    end

    self.draft = nextDraft
    self:MarkDirty()
end

function editor:CaptureBoxCorner(cornerName, source)
    if ( !istable(self.draft) or self.draft.type != "box" ) then
        return
    end

    local position = self:SnapVector(self:GetCapturePosition(source))
    if ( !isvector(position) ) then
        Notify("@zones.editor.noPosition", "error")
        return
    end

    if ( cornerName == "A" ) then
        self.draft.cornerA = position
    else
        self.draft.cornerB = position
    end

    self:SyncBoxGeometry()
    self:MarkDirty()
end

function editor:ResetBoxAroundPlayer()
    if ( !istable(self.draft) or self.draft.type != "box" ) then
        return
    end

    local origin = self:SnapVector(self:GetCapturePosition("player") or vector_origin)
    local extent = self:GetDefaultBoxExtent()

    self.draft.cornerA = self:SnapVector(origin - Vector(extent, extent, extent))
    self.draft.cornerB = self:SnapVector(origin + Vector(extent, extent, extent))
    self:SyncBoxGeometry()
    self:MarkDirty()
end

function editor:CaptureOrigin(source)
    if ( !istable(self.draft) ) then
        return
    end

    local position = self:SnapVector(self:GetCapturePosition(source))
    if ( !isvector(position) ) then
        Notify("@zones.editor.noPosition", "error")
        return
    end

    if ( self.draft.type == "sphere" ) then
        self.draft.center = position
    elseif ( self.draft.type == "pvs" or self.draft.type == "trace" ) then
        self.draft.origin = position
    else
        return
    end

    self:MarkDirty()
end

function editor:AdjustRadius(delta)
    if ( !istable(self.draft) ) then
        return
    end

    if ( self.draft.type != "sphere" and self.draft.type != "pvs" and self.draft.type != "trace" ) then
        return
    end

    local radius = tonumber(self.draft.radius) or self:GetDefaultRadius()
    radius = math.Clamp(radius + delta, self.draft.type == "sphere" and 1 or 0, self:GetMaxRadius())
    radius = self:SnapNumber(radius)
    radius = math.Clamp(radius, self.draft.type == "sphere" and 1 or 0, self:GetMaxRadius())
    self.draft.radius = math.Round(radius, 2)
    self:MarkDirty()
end

function editor:PromptName()
    if ( !istable(self.draft) ) then
        return
    end

    self:PromptForText(marauth.language:Get("zones.editor.prompt.name.title"), marauth.language:Get("zones.editor.prompt.name.body"), self.draft.name or "", function(text)
        text = self:SanitizeString(text, self.maxStringLength)
        if ( !text ) then
            Notify("@zones.editor.error.nameEmpty", "error")
            return
        end

        self.draft.name = text
        self:MarkDirty()
    end)
end

function editor:PromptPriority()
    if ( !istable(self.draft) ) then
        return
    end

    self:PromptForText(marauth.language:Get("zones.editor.prompt.priority.title"), marauth.language:Get("zones.editor.prompt.priority.body"), tostring(self.draft.priority or 0), function(text)
        local number = tonumber(text)
        if ( !number ) then
            Notify("@zones.editor.error.priorityNumber", "error")
            return
        end

        self.draft.priority = self:SanitizePriority(number)
        self:MarkDirty()
    end)
end

function editor:PromptRadius()
    if ( !istable(self.draft) ) then
        return
    end

    if ( self.draft.type != "sphere" and self.draft.type != "pvs" and self.draft.type != "trace" ) then
        return
    end

    self:PromptForText(marauth.language:Get("zones.editor.prompt.radius.title"), marauth.language:Get("zones.editor.prompt.radius.body"), tostring(self.draft.radius or self:GetDefaultRadius()), function(text)
        local number = tonumber(text)
        if ( !number ) then
            Notify("@zones.editor.error.radiusNumber", "error")
            return
        end

        local radius = self:SanitizeRadius(number, self.draft.type != "sphere")
        if ( !radius ) then
            Notify("@zones.editor.error.radiusRange", "error")
            return
        end

        radius = self:SnapNumber(radius)
        radius = math.Clamp(radius, self.draft.type == "sphere" and 1 or 0, self:GetMaxRadius())
        self.draft.radius = radius
        self:MarkDirty()
    end)
end

function editor:GetValueType(value)
    if ( isstring(value) ) then
        return "string"
    end

    if ( isnumber(value) ) then
        return "number"
    end

    if ( isbool(value) ) then
        return "boolean"
    end

    if ( isvector(value) ) then
        return "vector"
    end

    if ( isangle(value) ) then
        return "angle"
    end

    if ( istable(value) ) then
        return "table"
    end

    return "unknown"
end

local VALUE_TYPE_LABELS = {
    string = "zones.value_type.string",
    number = "zones.value_type.number",
    boolean = "zones.value_type.boolean",
    vector = "zones.value_type.vector",
    angle = "zones.value_type.angle",
    table = "zones.value_type.table",
}

function editor:FormatVector(value)
    if ( !isvector(value) ) then
        return "0 0 0"
    end

    return string.format("%.2f %.2f %.2f", value.x, value.y, value.z)
end

function editor:FormatValue(value)
    local valueType = self:GetValueType(value)

    if ( valueType == "string" ) then
        return value
    end

    if ( valueType == "number" ) then
        return tostring(value)
    end

    if ( valueType == "boolean" ) then
        return value and "true" or "false"
    end

    if ( valueType == "vector" ) then
        return self:FormatVector(value)
    end

    return "[" .. marauth.language:Get(VALUE_TYPE_LABELS[valueType] or "zones.value_type.unknown") .. "]"
end

function editor:ParseVector(text)
    if ( !isstring(text) ) then
        return nil
    end

    text = string.Trim(text)
    text = string.gsub(text, "[(),]", " ")

    local parts = {}
    for number in string.gmatch(text, "[%-]?[%d%.]+") do
        parts[#parts + 1] = tonumber(number)
    end

    if ( #parts < 3 ) then
        return nil
    end

    return Vector(parts[1] or 0, parts[2] or 0, parts[3] or 0)
end

function editor:SetProperty(kind, key, value, previousKey)
    if ( !istable(self.draft) ) then
        return
    end

    kind = string.lower(kind or "")
    if ( kind != "flags" and kind != "data" ) then
        return
    end

    local sanitizedKey = self:SanitizeString(key, self.maxKeyLength)
    if ( !sanitizedKey ) then
        Notify("@zones.editor.error.keyEmpty", "error")
        return
    end

    self.draft[kind] = self.draft[kind] or {}

    if ( previousKey and previousKey != sanitizedKey ) then
        self.draft[kind][previousKey] = nil
    end

    self.draft[kind][sanitizedKey] = value
    self:MarkDirty()
end

function editor:RemoveProperty(kind, key)
    if ( !istable(self.draft) or !istable(self.draft[kind]) ) then
        return
    end

    self.draft[kind][key] = nil
    self:MarkDirty()
end

function editor:PromptPropertyKey(kind, currentKey, callback)
    self:PromptForText(marauth.language:Get("zones.editor.prompt.key.title", string.upper(kind)), marauth.language:Get("zones.editor.prompt.key.body"), currentKey or "", function(text)
        local key = self:SanitizeString(text, self.maxKeyLength)
        if ( !key ) then
            Notify("@zones.editor.error.keyEmpty", "error")
            return
        end

        if ( isfunction(callback) ) then
            callback(key)
        end
    end)
end

function editor:PromptPropertyValue(kind, valueType, key, previousKey, currentValue)
    local title = string.format("%s.%s", kind, key)

    if ( valueType == "table" ) then
        self:PromptForText(title, marauth.language:Get("zones.editor.prompt.json.body"), util.TableToJSON(currentValue or {}, true), function(text)
            local value = util.JSONToTable(text)
            if ( !istable(value) ) then
                Notify("@zones.editor.error.json", "error")
                return
            end

            self:SetProperty(kind, key, value, previousKey)
        end)

        return
    end

    if ( valueType == "boolean" ) then
        self:Query(
            marauth.language:Get("zones.editor.boolean.body"),
            title,
            marauth.language:Get("zones.editor.boolean.true"),
            function()
                self:SetProperty(kind, key, true, previousKey)
            end,
            marauth.language:Get("zones.editor.boolean.false"),
            function()
                self:SetProperty(kind, key, false, previousKey)
            end,
            marauth.language:Get("zones.common.cancel")
        )

        return
    end

    local defaultValue = currentValue != nil and self:FormatValue(currentValue) or ""
    local subtitle = marauth.language:Get("zones.editor.prompt.value.body")

    if ( valueType == "vector" ) then
        subtitle = marauth.language:Get("zones.editor.prompt.value.vector")
    elseif ( valueType == "number" ) then
        subtitle = marauth.language:Get("zones.editor.prompt.value.number")
    end

    self:PromptForText(title, subtitle, defaultValue, function(text)
        local value = nil

        if ( valueType == "string" ) then
            value = text
        elseif ( valueType == "number" ) then
            value = tonumber(text)
            if ( !value ) then
                Notify("@zones.editor.error.number", "error")
                return
            end
        elseif ( valueType == "vector" ) then
            value = self:ParseVector(text)
            if ( !value ) then
                Notify("@zones.editor.error.vector", "error")
                return
            end
        end

        self:SetProperty(kind, key, value, previousKey)
    end)
end

function editor:ChoosePropertyType(kind, previousKey, currentValue)
    local function startWithType(valueType)
        self:PromptPropertyKey(kind, previousKey, function(key)
            self:PromptPropertyValue(kind, valueType, key, previousKey, currentValue)
        end)
    end

    local menu = self:CreateMenu()
    for _, definition in ipairs({ { marauth.language:Get("zones.editor.kind.text"), "string" }, { marauth.language:Get("zones.editor.kind.number"), "number" }, { marauth.language:Get("zones.editor.kind.boolean"), "boolean" }, { marauth.language:Get("zones.editor.kind.vector"), "vector" }, { marauth.language:Get("zones.editor.kind.table"), "table" } }) do
        local valueType = definition[2]
        menu:AddOption(definition[1], function()
            startWithType(valueType)
        end)
    end

    menu:Open()
end

function editor:OpenPropertyMenu(kind, key)
    if ( !istable(self.draft) ) then
        return
    end

    self.draft[kind] = self.draft[kind] or {}

    if ( !key ) then
        self:ChoosePropertyType(kind)
        return
    end

    local currentValue = self.draft[kind][key]
    local valueType = self:GetValueType(currentValue)

    if ( valueType != "string" and valueType != "number" and valueType != "boolean" and valueType != "vector" and valueType != "table" ) then
        self:Query(
            marauth.language:Get("zones.editor.unsupported.body"),
            string.format("%s.%s", kind, key),
            marauth.language:Get("zones.editor.remove"),
            function()
                self:RemoveProperty(kind, key)
            end,
            marauth.language:Get("zones.common.cancel")
        )

        return
    end

    self:Query(
        marauth.language:Get("zones.editor.property.body"),
        string.format("%s.%s", kind, key),
        marauth.language:Get("zones.editor.property.edit"),
        function()
            self:PromptPropertyKey(kind, key, function(newKey)
                self:PromptPropertyValue(kind, valueType, newKey, key, currentValue)
            end)
        end,
        marauth.language:Get("zones.common.delete"),
        function()
            self:RemoveProperty(kind, key)
        end,
        marauth.language:Get("zones.common.cancel")
    )
end

function editor:GetPropertyRows(kind)
    local rows = {}
    local container = istable(self.draft) and self.draft[kind] or nil

    if ( !istable(container) ) then
        return rows
    end

    for key, value in pairs(container) do
        rows[#rows + 1] = {
            key = tostring(key),
            value = value,
            formatted = self:FormatValue(value),
            valueType = self:GetValueType(value),
        }
    end

    table.sort(rows, function(a, b)
        return string.lower(a.key) < string.lower(b.key)
    end)

    return rows
end

function editor:CanSaveDraft()
    return istable(self.draft)
end

function editor:SaveDraft()
    if ( !self:CanSaveDraft() ) then
        return
    end

    if ( self.draft.type == "box" ) then
        self:SyncBoxGeometry()
    end

    local payload = {
        action = "save",
        zoneId = self.draft.id,
        draft = self.draft,
    }

    net.Start("marauth.zones.editor.action")
        net.WriteTable(payload)
    net.SendToServer()
end

function editor:DeleteSelected()
    local zone = self:GetSelectedZone()
    if ( !zone ) then
        Notify("@zones.editor.error.selectDelete", "error")
        return
    end

    self:Query(
        marauth.language:Get("zones.editor.delete.body", zone.id, zone.name or marauth.language:Get("zones.common.unnamed")),
        marauth.language:Get("zones.editor.title"),
        marauth.language:Get("zones.common.delete"),
        function()
            local payload = {
                action = "delete",
                zoneId = zone.id,
            }

            net.Start("marauth.zones.editor.action")
                net.WriteTable(payload)
            net.SendToServer()
        end,
        marauth.language:Get("zones.common.cancel")
    )
end

function editor:DuplicateSelected()
    local zone = self:GetSelectedZone()
    if ( !zone ) then
        Notify("@zones.editor.error.selectDuplicate", "error")
        return
    end

    local payload = {
        action = "duplicate",
        zoneId = zone.id,
    }

    net.Start("marauth.zones.editor.action")
        net.WriteTable(payload)
    net.SendToServer()
end

function editor:TeleportSelected()
    local zone = self:GetSelectedZone()
    if ( !zone ) then
        Notify("@zones.editor.error.selectTeleport", "error")
        return
    end

    local payload = {
        action = "teleport",
        zoneId = zone.id,
    }

    net.Start("marauth.zones.editor.action")
        net.WriteTable(payload)
    net.SendToServer()
end

function editor:ComputeLookTarget()
    local client = GetClient()
    if ( !self.active or !marauth.util:IsValidPlayer(client) ) then
        self.lookTargetId = nil
        return
    end

    local position = self:GetCapturePosition("look")
    if ( !isvector(position) ) then
        self.lookTargetId = nil
        return
    end

    local bestZone = nil
    local bestScore = math.huge
    local eyePos = client:EyePos()

    for _, zone in pairs(marauth.zone.stored or {}) do
        local anchor = self:GetZoneAnchor(zone)
        if ( !isvector(anchor) ) then
            continue
        end

        local distToEye = anchor:DistToSqr(eyePos)
        if ( distToEye > self.drawDistanceSqr ) then
            continue
        end

        local distance = self:DistanceToZone(zone, position)
        local score = distance + math.sqrt(distToEye) * 0.05

        if ( score < bestScore and distance < 192 ) then
            bestScore = score
            bestZone = zone
        end
    end

    self.lookTargetId = bestZone and bestZone.id or nil
end

function editor:SelectLookTarget()
    if ( !self.lookTargetId ) then
        Notify("@zones.editor.error.lookNearby", "error")
        return
    end

    self:LoadZone(self.lookTargetId, false)
end

function editor:HandleCommit(payload)
    if ( !istable(payload) ) then
        return
    end

    local action = isstring(payload.action) and string.lower(payload.action) or ""
    local zoneId = payload.zoneId

    if ( action == "save" or action == "duplicate" ) then
        if ( zoneId and marauth.zone:Get(zoneId) ) then
            self:LoadZone(zoneId, true)
        end

        return
    end

    if ( action == "delete" ) then
        if ( self.selectedId == zoneId ) then
            self.selectedId = nil
        end

        self.draft = nil
        self.dirty = false
        self:RefreshPanel()
        return
    end

    self:RefreshPanel()
end

function editor:HandleZonesSynced()
    if ( self.selectedId and !marauth.zone:Get(self.selectedId) ) then
        self.selectedId = nil
    end

    if ( self.draft and self.draft.id and !marauth.zone:Get(self.draft.id) and !self.dirty ) then
        self.draft = nil
    end

    if ( self.active ) then
        self:EnsurePanel()
        self:RefreshPanel()
    end
end
