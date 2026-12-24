--- Typed authored-property controls for the live world editor.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor

local ui = EDITOR.panelUI

local function IsFinite(value)
    return isnumber(value) and value == value and math.abs(value) < math.huge
end

local function ComponentValues(value, fieldType)
    if ( fieldType == "angle" ) then
        return { value and value.p or 0, value and value.y or 0, value and value.r or 0 }
    end

    if ( fieldType == "color" ) then
        return { value and value.r or 255, value and value.g or 255, value and value.b or 255, value and value.a or 255 }
    end

    return { value and value.x or 0, value and value.y or 0, value and value.z or 0 }
end

local FIELD = {}

function FIELD:Init()
    self:Dock(TOP)
    self:DockMargin(0, 0, 0, ScreenScale(1))
    self:SetTall(ScreenScale(11))
    self.caption = ui.Caption(self, "")
    self.caption:Dock(LEFT)
    self.caption:SetWide(ScreenScale(30))
    self.host = self:Add("EditablePanel")
    self.host:Dock(FILL)
    self.entries = {}
    self.bDirty = false
end

--- Marks an edited field with a bar in the gutter until it is applied or reverted.
function FIELD:PaintOver(_, h)
    if ( self.bDirty ) then
        ui.Rect(0, 0, math.max(2, ScreenScale(0.5)), h, ui.colors.warning)
    end
end

function FIELD:MakeEntry(placeholder)
    local entry = self.host:Add("DTextEntry")
    ui.StyleEntry(entry, placeholder)
    entry:SetUpdateOnType(true)
    entry.editorField = self

    entry.OnValueChange = function(this)
        this.editorField:MarkDirty()
    end

    entry.OnEnter = function(this)
        this.editorField:GetInspector():ApplyChanges()
    end

    entry.OnKeyCode = function(this, key)
        this.editorField:HandleEntryKey(key)
    end

    self.entries[#self.entries + 1] = entry

    return entry
end

function FIELD:HandleEntryKey(key)
    local inspector = self:GetInspector()

    if ( key == KEY_PAD_ENTER ) then
        inspector:ApplyChanges()
    elseif ( key == KEY_ESCAPE and isfunction(inspector.GetBoundsPreview) and inspector:GetBoundsPreview() ) then
        EDITOR:CancelDraft()
    end
end

function FIELD:GetInspector()
    return self.inspector
end

function FIELD:MarkDirty()
    if ( self.bSettingValue or self.definition.readOnly ) then
        return
    end

    self.bDirty = true
    self.editRevision = (self.editRevision or 0) + 1
    self:GetInspector():UpdateApplyState()
end

function FIELD:SetDefinition(definition, inspector)
    self.definition = definition
    self.inspector = inspector
    self.caption:SetText(ui.Spaced(marauth.language:Translate(definition.label or definition.id)))
    self.host:Clear()
    self.entries = {}
    local fieldType = definition.type

    if ( fieldType == "boolean" ) then
        self.toggle = self.host:Add("marauth.builder.editor.action")
        self.toggle:Dock(FILL)

        self.toggle:SetCallback(function()
            self.booleanValue = !self.booleanValue
            self:UpdateToggle()
            self:MarkDirty()
        end)
    elseif ( fieldType == "choice" ) then
        self.choice = self.host:Add("DComboBox")
        self.choice:Dock(FILL)
        ui.StyleChoice(self.choice)

        self.choice.OnSelect = function(_, _, _, value)
            self.choiceValue = value
            self:MarkDirty()
        end

        for key, option in pairs(definition.choices or {}) do
            local value = option

            if ( istable(option) ) then
                value = option.value

                if ( value == nil ) then
                    value = option.id
                end
            end

            local label = marauth.language:Translate(istable(option) and (option.label or option.name or tostring(value)) or tostring(option))

            if ( !isnumber(key) and !istable(option) ) then
                value = key
            end

            self.choice:AddChoice(label, value)
        end
    elseif ( fieldType == "typed_map" ) then
        self:BuildMapEditor()
    else
        local count = (fieldType == "vector" or fieldType == "angle") and 3 or (fieldType == "color" and 4 or 1)
        local labels = fieldType == "angle" and { "P", "Y", "R" } or (fieldType == "color" and { "R", "G", "B", "A" } or { "X", "Y", "Z" })

        for i = 1, count do
            local entry = self:MakeEntry(count > 1 and labels[i] or marauth.language:Get("builder.panel.map.value"))
            entry:SetEditable(definition.readOnly != true)
            entry:SetEnabled(definition.readOnly != true)
        end
    end

    if ( IsValid(self.toggle) ) then
        self.toggle:SetLocked(definition.readOnly == true)
    end

    if ( IsValid(self.choice) ) then
        self.choice:SetEnabled(definition.readOnly != true)
    end
end

--- Shows a boolean field's value as a tick or a cross beside its word.
function FIELD:UpdateToggle()
    if ( self.booleanValue == nil and self.bMixed ) then
        self.toggle:SetGlyph("info")
        self.toggle.glyphColor = ui.colors.muted
        self.toggle:SetAction(marauth.language:Get("builder.panel.value.mixed"))
        return
    end

    self.toggle:SetGlyph(self.booleanValue and "apply" or "cancel")
    self.toggle.glyphColor = self.booleanValue and ui.colors.success or ui.colors.muted
    self.toggle:SetAction(marauth.language:Get(self.booleanValue and "builder.panel.value.enabled" or "builder.panel.value.disabled"))
end

function FIELD:BuildMapEditor()
    self.caption:Dock(TOP)
    self.caption:SetTall(ScreenScale(7))
    self.mapRows = {}
    self.mapHost = self.host:Add("EditablePanel")
    self.mapHost:Dock(TOP)
    self.mapHost:SetTall(0)
    self.addMapEntry = self.host:Add("marauth.builder.editor.action")
    self.addMapEntry:Dock(TOP)
    self.addMapEntry:SetGlyph("gridlarger")
    self.addMapEntry:SetAction(marauth.language:Get("builder.panel.map.add"))
    self.addMapEntry:SetLocked(self.definition.readOnly == true)

    self.addMapEntry:SetCallback(function()
        local fieldType = self.definition.valueType or "string"
        local value = ""

        if ( fieldType == "number" ) then
            value = 0
        elseif ( fieldType == "boolean" ) then
            value = false
        end

        self:AddMapRow("", fieldType, value)
        self:MarkDirty()
    end)
end

function FIELD:AddMapRow(key, fieldType, value)
    fieldType = self.definition.valueType or fieldType
    local row = self.mapHost:Add("EditablePanel")
    row:Dock(TOP)
    row:SetTall(ScreenScale(24))
    row.key = row:Add("DTextEntry")
    ui.StyleEntry(row.key, marauth.language:Get("builder.panel.map.key"))
    row.key:SetText(tostring(key))
    row.kind = row:Add("DComboBox")
    ui.StyleChoice(row.kind)
    row.kind:AddChoice(marauth.language:Get("builder.panel.type.text"), "string")
    row.kind:AddChoice(marauth.language:Get("builder.panel.type.number"), "number")
    row.kind:AddChoice(marauth.language:Get("builder.panel.type.boolean"), "boolean")
    row.kind:SetValue(fieldType == "number" and marauth.language:Get("builder.panel.type.number") or (fieldType == "boolean" and marauth.language:Get("builder.panel.type.boolean") or marauth.language:Get("builder.panel.type.text")))
    row.fieldType = fieldType
    row.kind:SetEnabled(!self.definition.valueType and !self.definition.readOnly)
    row.value = row:Add("DTextEntry")
    ui.StyleEntry(row.value, fieldType == "boolean" and "true / false" or marauth.language:Get("builder.panel.map.value"))
    row.value:SetText(tostring(value))
    row.remove = row:Add("marauth.builder.editor.action")
    row.remove.glyph = "cancel"
    row.remove:SetAction("")

    row.remove:SetCallback(function()
        table.RemoveByValue(self.mapRows, row)
        row:Remove()
        self:SizeMapEditor()
        self:MarkDirty()
    end)

    row.kind.OnSelect = function(_, _, _, selected)
        row.fieldType = selected
        row.value:SetPlaceholderText(selected == "boolean" and "true / false" or marauth.language:Get("builder.panel.map.value"))
        self:MarkDirty()
    end

    row.key.OnValueChange = function()
        self:MarkDirty()
    end

    row.value.OnValueChange = function()
        self:MarkDirty()
    end

    row.value.OnEnter = function()
        self:GetInspector():ApplyChanges()
    end

    row.key.OnKeyCode = function(_, keyCode)
        self:HandleEntryKey(keyCode)
    end

    row.value.OnKeyCode = function(_, keyCode)
        self:HandleEntryKey(keyCode)
    end

    row.PerformLayout = function(this, w, h)
        local removeWide = ScreenScale(10)
        local kindWide = ScreenScale(28)
        local firstHeight = ScreenScale(11)
        this.key:SetPos(0, 0)
        this.key:SetSize(math.max(1, w - kindWide - removeWide), firstHeight)
        this.kind:SetPos(w - kindWide - removeWide, 0)
        this.kind:SetSize(kindWide, firstHeight)
        this.remove:SetPos(w - removeWide, 0)
        this.remove:SetSize(removeWide, firstHeight)
        this.value:SetPos(0, firstHeight)
        this.value:SetSize(w, h - firstHeight)
    end

    if ( self.definition.readOnly ) then
        row.key:SetEditable(false)
        row.value:SetEditable(false)
        row.kind:SetEnabled(false)
        row.remove:SetLocked(true)
    end

    self.mapRows[#self.mapRows + 1] = row
    self:SizeMapEditor()
end

function FIELD:SizeMapEditor()
    local rowHeight = ScreenScale(24)
    self.mapHost:SetTall(#self.mapRows * rowHeight)
    self:SetTall(ScreenScale(20) + #self.mapRows * rowHeight)
    self:InvalidateLayout()

    if ( IsValid(self.inspector) and self.inspector.ResizeFieldHost ) then
        self.inspector:ResizeFieldHost()
    end
end

function FIELD:SetValue(value)
    self.bSettingValue = true
    self.bDirty = false
    self.bPreviewValue = false
    self.previewValue = nil
    local fieldType = self.definition.type

    if ( fieldType == "boolean" ) then
        self.booleanValue = ( value != nil or !self.bMixed ) and value == true or nil
        self:UpdateToggle()
    elseif ( fieldType == "choice" ) then
        self.choiceValue = value
        self.choice:SetValue(tostring(value or ""))

        for index, choiceValue in pairs(self.choice.Data or {}) do
            if ( choiceValue == value ) then
                self.choice:ChooseOptionID(index)
                break
            end
        end
    elseif ( fieldType == "typed_map" ) then
        for _, row in ipairs(self.mapRows) do
            row:Remove()
        end

        self.mapRows = {}

        for key, mapValue in SortedPairs(istable(value) and value or {}) do
            self:AddMapRow(key, type(mapValue), mapValue)
        end

        self:SizeMapEditor()
    elseif ( fieldType == "vector" or fieldType == "angle" or fieldType == "color" ) then
        for i, component in ipairs(ComponentValues(value, fieldType)) do
            self.entries[i]:SetText(tostring(math.Round(component, 4)))
        end
    elseif ( IsValid(self.entries[1]) ) then
        self.entries[1]:SetText(value != nil and tostring(value) or "")
    end

    self.bSettingValue = false
end

function FIELD:HasEditedFocus()
    for _, entry in ipairs(self.entries) do
        if ( entry:HasFocus() ) then
            return true
        end
    end

    for _, row in ipairs(self.mapRows or {}) do
        if ( row.key:HasFocus() or row.value:HasFocus() ) then
            return true
        end
    end

    return self.bDirty
end

function FIELD:ReadValue()
    local definition = self.definition
    local fieldType = definition.type

    if ( fieldType == "boolean" ) then
        return self.booleanValue == true
    end

    if ( fieldType == "choice" ) then
        return self.choiceValue
    end

    if ( fieldType == "typed_map" ) then
        local values = {}

        for _, row in ipairs(self.mapRows) do
            local key = string.Trim(row.key:GetValue())
            local raw = row.value:GetValue()
            local value = raw

            if ( key == "" or #key > 64 or values[key] != nil ) then
                return nil, marauth.language:Get("builder.panel.error.unique_keys")
            end

            if ( definition.numericKeys ) then
                local index = tonumber(key)

                if ( !IsFinite(index) or index != math.floor(index) or index < 0 or index > 63 ) then
                    return nil, marauth.language:Get("builder.panel.error.indices")
                end
            elseif ( !string.match(key, "^[%w_.%-]+$") ) then
                return nil, marauth.language:Get("builder.panel.error.key_chars")
            end

            if ( row.fieldType == "number" ) then
                value = tonumber(raw)

                if ( !IsFinite(value) ) then
                    return nil, marauth.language:Get("builder.panel.error.finite_number", key)
                end

                if ( definition.minimum and value < definition.minimum or definition.maximum and value > definition.maximum or definition.integer and value != math.floor(value) ) then
                    return nil, marauth.language:Get("builder.panel.error.range", key)
                end
            elseif ( row.fieldType == "boolean" ) then
                local lower = string.lower(string.Trim(raw))

                if ( lower != "true" and lower != "false" ) then
                    return nil, marauth.language:Get("builder.panel.error.boolean", key)
                end

                value = lower == "true"
            end

            values[key] = value
        end

        return values
    end

    if ( fieldType == "string" ) then
        local value = self.entries[1]:GetValue()

        if ( definition.maximum and #value > definition.maximum ) then
            return nil, marauth.language:Get("builder.panel.error.too_long", definition.label or definition.id)
        end

        return value
    end

    local values = {}

    for _, entry in ipairs(self.entries) do
        local value = tonumber(entry:GetValue())

        if ( !IsFinite(value) ) then
            return nil, marauth.language:Get("builder.panel.error.finite_numbers", definition.label or definition.id)
        end

        if ( definition.minimum and value < definition.minimum or definition.maximum and value > definition.maximum ) then
            return nil, marauth.language:Get("builder.panel.error.range", definition.label or definition.id)
        end

        if ( definition.integer and value != math.floor(value) ) then
            return nil, marauth.language:Get("builder.panel.error.whole", definition.label or definition.id)
        end

        values[#values + 1] = value
    end

    if ( fieldType == "vector" ) then
        return Vector(values[1], values[2], values[3])
    end

    if ( fieldType == "angle" ) then
        return Angle(values[1], values[2], values[3])
    end

    if ( fieldType == "color" ) then
        return Color(math.Clamp(values[1], 0, 255), math.Clamp(values[2], 0, 255), math.Clamp(values[3], 0, 255), math.Clamp(values[4], 0, 255))
    end

    return values[1]
end

function FIELD:PerformLayout(w)
    if ( self.definition and self.definition.type != "typed_map" ) then
        surface.SetFont("marauth.builder.editor.caption")
        local labelWide = surface.GetTextSize(marauth.language:Translate(self.definition.label or self.definition.id))
        local captionWide = ScreenScale(30)
        surface.SetFont("marauth.builder.editor.body")
        local minimumEntryWide = surface.GetTextSize("000.00") + ScreenScale(2)
        local count = math.max(1, #self.entries)
        local bStacked = labelWide > captionWide or w - captionWide < count * minimumEntryWide
        if ( self.bStacked != bStacked ) then
            self.bStacked = bStacked
            self.caption:Dock(bStacked and TOP or LEFT)
            self.caption:SetWide(captionWide)
            self.caption:SetTall(ScreenScale(7))
        end

        local tall = ScreenScale(bStacked and 19 or 11)

        if ( self:GetTall() != tall ) then
            self:SetTall(tall)

            if ( IsValid(self.inspector) ) then
                self.inspector:ResizeFieldHost()
            end
        end
    end

    local count = #self.entries
    local gap = ScreenScale(1)
    local hostWide = self.host:GetWide()

    for i, entry in ipairs(self.entries) do
        local wide = (hostWide - gap * (count - 1)) / count
        entry:SetPos((i - 1) * (wide + gap), 0)
        entry:SetSize(wide, self.host:GetTall())
    end
end

vgui.Register("marauth.builder.editor.field", FIELD, "EditablePanel")

--- Keeps geometry controls disabled while their state helpers are partially refreshing.
---@return boolean
---@return string|nil
function EDITOR:CanUseBoxControls()
    if ( isfunction(self.CanPreviewZoneBox) ) then
        return self:CanPreviewZoneBox()
    end

    return false, marauth.language:Get("builder.panel.zone.loading")
end

--- Returns the single box component used by geometry controls, including an unsaved placement.
---@return table|nil
---@return table|nil draft
function EDITOR:GetZoneBoxForControls()
    local draft = self.draft

    if ( draft and istable(draft.records) and #draft.records == 1 ) then
        local record = draft.records[1]

        if ( record.collection == "zones" and record.type == "box" ) then
            return record, draft
        end
    end

    local targets = self:GetTargets()

    if ( #targets == 1 and targets[1].collection == "zones" ) then
        local record = self:GetRecord("zones", targets[1].id)

        if ( record and record.type == "box" ) then
            return record
        end
    end
end

--- Fits a box preview to compiled room geometry around the editor's perspective camera.
function EDITOR:FitRoom()
    local bAllowed, reason = self:CanUseBoxControls()

    if ( !bAllowed or !isfunction(self.PreviewRoomBounds) ) then
        self:SetStatus(reason or marauth.language:Get("builder.panel.zone.loading"), false)
        return
    end

    local bPreviewed, previewReason = self:PreviewRoomBounds()
    self:SetStatus(previewReason or (bPreviewed and marauth.language:Get("builder.panel.zone.room_preview") or marauth.language:Get("builder.panel.zone.fit_hint")), bPreviewed)
end

--- Applies a bounds preview and matching inspector edits as one captured operation.
---@return boolean
---@return string|nil requestID
function EDITOR:ApplyPreview()
    local draft = self.draft

    if ( draft and draft.bBoundsPreview and draft.action == "update" and IsValid(self.frame) and IsValid(self.frame.inspector) ) then
        if ( !self.frame.inspector:GetBoundsPreview() ) then
            self:SetStatus(marauth.language:Get("builder.panel.zone.box_selected"), false)
            return false
        end

        return self.frame.inspector:ApplyChanges()
    end

    if ( draft and draft.bShape ) then
        local name = string.Trim(self.zoneName or "")

        if ( name != "" ) then
            draft.values.name = name
        end
    end

    return self:CommitDraft()
end

--- Updates geometry fields after a local preview changes or is cancelled.
function EDITOR:BoundsPreviewChanged()
    local bPreview = self.draft and self.draft.bBoundsPreview == true or false
    local bCancelled = self.bBoundsPreviewActive and !bPreview and !self.pendingOperation and !self.bClearingSubmittedPreview
    self.bBoundsPreviewActive = bPreview

    if ( IsValid(self.frame) and IsValid(self.frame.inspector) ) then
        self.frame.inspector:SyncBoundsPreview()
    end

    if ( bCancelled ) then
        self:SetStatus(marauth.language:Get("builder.panel.zone.bounds_cancelled"), true)
    end
end

local BOX_BOUNDS = {}

function BOX_BOUNDS:Init()
    self.fields = {}

    for index, id in ipairs({ "mins", "maxs" }) do
        local field = self:Add("marauth.builder.editor.field")
        field:SetDefinition({
            id = id,
            label = id == "mins" and marauth.language:Get("builder.panel.bounds.minimum") or marauth.language:Get("builder.panel.bounds.maximum"),
            type = "vector",
            minimum = -131072,
            maximum = 131072,
        }, self)
        field:SetZPos(index - 1)
        self.fields[id] = field
    end

    local hint = ui.Body(self, marauth.language:Get("builder.panel.bounds.hint"))
    hint:SetFont("marauth.builder.editor.caption")
    hint:SetZPos(2)
    self.footer = self:Add("EditablePanel")
    self.footer:Dock(BOTTOM)
    self.footer:SetZPos(3)
    self.footer:SetTall(ScreenScale(12))
    self.preview = self.footer:Add("marauth.builder.editor.action")
    self.preview:SetGlyph("eye")
    self.preview:SetAction(marauth.language:Get("builder.panel.bounds.preview"))
    self.preview:Dock(RIGHT)

    self.preview:SetCallback(function()
        self:ApplyChanges()
    end)

    self.cancel = self.footer:Add("marauth.builder.editor.action")
    self.cancel:SetAction(marauth.language:Get("builder.panel.action.cancel"))
    self.cancel:Dock(LEFT)

    self.cancel:SetCallback(function()
        self:CancelChanges()
    end)
end

function BOX_BOUNDS:SetBox(record, draft)
    self.box = { id = record.id, token = record.token }
    self.placementDraft = draft and draft.bPlacement and draft or nil
    self.fields.mins:SetValue(record.mins)
    self.fields.maxs:SetValue(record.maxs)

    for _, field in pairs(self.fields) do
        for _, entry in ipairs(field.entries) do
            entry.OnKeyCode = function(_, key)
                if ( key == KEY_ESCAPE ) then
                    self:CancelChanges()
                elseif ( key == KEY_PAD_ENTER ) then
                    self:ApplyChanges()
                end
            end
        end
    end

    self:UpdateApplyState()
end

function BOX_BOUNDS:UpdateApplyState()
    if ( IsValid(self.preview) ) then
        local bAllowed = EDITOR:CanUseBoxControls()
        self.preview:SetLocked(!bAllowed or EDITOR.pendingOperation != nil)
    end
end

function BOX_BOUNDS:ResizeFieldHost()
    self:InvalidateLayout()
end

function BOX_BOUNDS:ApplyChanges()
    local record = EDITOR:GetZoneBoxForControls()

    if ( !record or record.id != self.box.id or record.token != self.box.token or self.placementDraft and EDITOR.draft != self.placementDraft ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.bounds.changed"), false)
        return
    end

    local mins, reason = self.fields.mins:ReadValue()
    local maxs, maximumReason = self.fields.maxs:ReadValue()

    if ( reason or maximumReason ) then
        EDITOR:SetStatus(reason or maximumReason, false)
        return
    end

    local bPreviewed, previewReason = EDITOR:PreviewZoneBounds(mins, maxs)

    if ( !bPreviewed ) then
        EDITOR:SetStatus(previewReason or marauth.language:Get("builder.panel.bounds.unable"), false)
        return
    end

    EDITOR:SetStatus(marauth.language:Get("builder.panel.bounds.preview_ready"), true)
    self:CancelChanges()
end

function BOX_BOUNDS:CancelChanges()
    if ( IsValid(self.window) ) then
        self.window:Close()
    end
end

function BOX_BOUNDS:RestoreEditorFocus()
    if ( IsValid(self.editorFrame) and EDITOR.frame == self.editorFrame and self.editorFrame:IsVisible() ) then
        self.editorFrame:RequestFocus()
    end
end

function BOX_BOUNDS:OnKeyCodePressed(key)
    if ( key == KEY_ESCAPE ) then
        self:CancelChanges()
    elseif ( key == KEY_ENTER or key == KEY_PAD_ENTER ) then
        self:ApplyChanges()
    end
end

vgui.Register("marauth.builder.editor.box_bounds", BOX_BOUNDS, "EditablePanel")

--- Opens wider numeric controls without committing any authored geometry.
function EDITOR:OpenBoxBounds()
    local bAllowed, reason = self:CanUseBoxControls()
    local record, draft = self:GetZoneBoxForControls()

    if ( !bAllowed or !record ) then
        self:SetStatus(reason or marauth.language:Get("builder.panel.bounds.select"), false)
        return
    end

    local window = ui.Modal(marauth.language:Get("builder.panel.bounds.title"), ScreenScale(210), ScreenScale(95))
    local panel = window:Add("marauth.builder.editor.box_bounds")
    panel:Dock(FILL)
    panel.window = window
    panel.editorFrame = self.frame
    panel:SetBox(record, draft)

    window.OnKeyCodePressed = function(_, key)
        panel:OnKeyCodePressed(key)
    end

    window.OnClose = function()
        panel:RestoreEditorFocus()
    end
end

local SUBJECT = {}

function SUBJECT:Init()
    self:SetTall(ScreenScale(15))
    self.title = ""
    self.detail = ""
end

--- Names what the inspector is showing.
---@param glyph? string
---@param color? Color
---@param title string
---@param detail string
function SUBJECT:SetSubject(glyph, color, title, detail)
    self.glyph = glyph
    self.color = color
    self.title = title
    self.detail = detail
end

function SUBJECT:Paint(w, h)
    local x = 0

    if ( self.glyph ) then
        ui.Sunken(0, 0, h, h, ui.colors.well)
        ui.DrawGlyph(self.glyph, h / 2, h / 2, math.floor(h * 0.62), self.color)
        x = h + ScreenScale(2)
    end

    draw.SimpleText(ui.Truncate(self.title, "marauth.builder.editor.heading", w - x), "marauth.builder.editor.heading", x, h * 0.32, ui.colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(ui.Truncate(self.detail, "marauth.builder.editor.caption", w - x), "marauth.builder.editor.caption", x, h * 0.74, ui.colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.builder.editor.subject", SUBJECT, "EditablePanel")

local PANEL = {}

function PANEL:Init()
    self.fields = {}
    self.targetKey = ""
    self.subject = self:Add("marauth.builder.editor.subject")
    self.subject:Dock(TOP)
    self.subject:SetZPos(0)
    self.subject:DockMargin(0, 0, 0, ScreenScale(2))
    self.subject:SetVisible(false)
    self.emptyText = self:Add("DLabel")
    self.emptyText:SetFont("marauth.builder.editor.caption")
    self.emptyText:SetTextColor(ui.colors.muted)
    self.emptyText:SetContentAlignment(8)
    self.emptyText:SetWrap(true)
    self.zoneActions = self:Add("EditablePanel")
    self.zoneActions:Dock(TOP)
    self.zoneActions:SetZPos(1)
    self.zoneActions:SetTall(0)
    self.zoneActions:SetVisible(false)
    self.zoneActionButtons = {}
    self.fitRoom = self.zoneActions:Add("marauth.builder.editor.action")
    self.fitRoom:Dock(TOP)
    self.fitRoom:SetZPos(0)
    self.fitRoom:SetGlyph("fitroom")
    self.fitRoom:SetAction(marauth.language:Get("builder.panel.zone.fit_camera"))
    self.fitRoom.editorHint = marauth.language:Get("builder.panel.zone.fit_camera_hint")

    self.fitRoom:SetCallback(function()
        EDITOR:FitRoom()
    end)

    self.editBounds = self.zoneActions:Add("marauth.builder.editor.action")
    self.editBounds:Dock(TOP)
    self.editBounds:SetZPos(1)
    self.editBounds:SetGlyph("resize")
    self.editBounds:SetAction(marauth.language:Get("builder.panel.zone.edit_bounds"))

    self.editBounds:SetCallback(function()
        EDITOR:OpenBoxBounds()
    end)

    self.footer = self:Add("EditablePanel")
    self.footer:Dock(BOTTOM)
    self.footer:SetZPos(2)
    self.footer:SetTall(ScreenScale(12))
    self.apply = self.footer:Add("marauth.builder.editor.action")
    self.apply:Dock(LEFT)
    self.apply:SetGlyph("apply")
    self.apply.glyphColor = ui.colors.success
    self.apply:SetAction(marauth.language:Get("builder.panel.action.apply"))
    self.apply:SetLocked(true)

    self.apply:SetCallback(function()
        self:ApplyChanges()
    end)

    self.revert = self.footer:Add("marauth.builder.editor.action")
    self.revert:Dock(RIGHT)
    self.revert:SetGlyph("undo")
    self.revert:SetAction(marauth.language:Get("builder.panel.action.revert"))

    self.revert:SetCallback(function()
        self:RevertChanges()
    end)

    self.scroll = ui.StyleScroll(self:Add("DScrollPanel"))
    self.scroll:Dock(FILL)
    self.scroll:SetZPos(3)
    self.fieldHost = self.scroll:Add("EditablePanel")
    self.fieldHost:Dock(TOP)
    self.fieldHost:SetTall(0)
    self:ShowEmpty(marauth.language:Get("builder.panel.inspect.empty"))
end

--- Hides the property list and explains what to do instead, beneath a large ghosted glyph.
---@param message string
function PANEL:ShowEmpty(message)
    self.bEmpty = true
    self.subject:SetVisible(false)
    self.footer:SetVisible(false)
    self.scroll:SetVisible(false)
    self.emptyText:SetVisible(true)
    self.emptyText:SetText(message)
    self:InvalidateLayout()
end

--- Shows the property list under a line naming its subject.
---@param glyph? string
---@param color? Color
---@param title string
---@param detail string
function PANEL:ShowSubject(glyph, color, title, detail)
    self.bEmpty = false
    self.subject:SetSubject(glyph, color, title, detail)
    self.subject:SetVisible(true)
    self.footer:SetVisible(true)
    self.scroll:SetVisible(true)
    self.emptyText:SetVisible(false)
    self:InvalidateLayout()
end

function PANEL:PerformLayout(w, h)
    local pad = ScreenScale(6)
    local top = math.floor(h * 0.5)
    self.emptyText:SetPos(pad, top)
    self.emptyText:SetSize(math.max(1, w - pad * 2), math.max(1, h - top))
end

function PANEL:Paint(w, h)
    if ( self.bEmpty ) then
        ui.DrawGlyph("properties", w / 2, h * 0.36, ScreenScale(18), ui.colors.line)
    end
end

--- Shows one button per registered zone action that applies to the selected zone, returning how many are showing.
---@return number count
function PANEL:UpdateRegisteredZoneActions()
    local record = EDITOR:GetSelectedZone()
    local count = 0

    for id, action in SortedPairs(BUILDER.zoneActions) do
        local bVisible = record != nil and (!action.IsVisible or action.IsVisible(record) == true)
        local button = self.zoneActionButtons[id]

        if ( bVisible and !IsValid(button) ) then
            button = self.zoneActions:Add("marauth.builder.editor.action")
            button:Dock(TOP)
            button:SetZPos(2)
            button:SetAction(marauth.language:Translate(action.label))
            button.editorHint = action.hint

            button:SetCallback(function()
                local selected = EDITOR:GetSelectedZone()

                if ( selected ) then
                    action.OnRun(selected)
                end
            end)

            self.zoneActionButtons[id] = button
        end

        if ( IsValid(button) ) then
            button:SetVisible(bVisible)
        end

        count = count + (bVisible and 1 or 0)
    end

    return count
end

function PANEL:UpdateZoneActions()
    local bBox = EDITOR:GetZoneBoxForControls() != nil
    local bAllowed = EDITOR:CanUseBoxControls()
    local registered = self:UpdateRegisteredZoneActions()
    local bVisible = bBox or registered > 0
    local tall = bVisible and ScreenScale(10.5) * ((bBox and 2 or 0) + registered) or 0
    self.fitRoom:SetLocked(!bAllowed)
    self.editBounds:SetLocked(!bAllowed)

    if ( self.fitRoom:IsVisible() != bBox ) then
        self.fitRoom:SetVisible(bBox)
        self.editBounds:SetVisible(bBox)
        self.zoneActions:InvalidateLayout()
    end

    if ( self.zoneActions:IsVisible() != bVisible or self.zoneActions:GetTall() != tall ) then
        self.zoneActions:SetVisible(bVisible)
        self.zoneActions:SetTall(tall)
        self:InvalidateLayout()
    end
end

function PANEL:InspectSelection()
    local targets = EDITOR:GetTargets()

    if ( #targets > 1 ) then
        self:InspectMany(targets)
        return
    end

    if ( #targets != 1 ) then
        self.bApplying = false
        self.applyRequestID = nil
        self.pendingInspection = nil
        self.requestID = nil
        self.deferredInspection = nil
        EDITOR.inspection = nil
        self.targetKey = ""
        self:ShowEmpty(marauth.language:Get("builder.panel.inspect.empty"))

        for _, field in pairs(self.fields) do
            field:SetVisible(false)
            field:SetTall(0)
        end

        self.fieldHost:SetTall(0)
        self:UpdateApplyState()
        return
    end

    local target = targets[1]
    local key = target.collection .. ":" .. target.id
    self.multiTargets = nil

    if ( self.targetKey != key ) then
        self.bApplying = false
        self.applyRequestID = nil
        self.targetKey = key
        self.scroll:GetVBar():SetScroll(0)
        self.fields = {}
        self.fieldHost:Clear()
        EDITOR.inspection = nil
        self.deferredInspection = nil
        self:ShowSubject("spinner", ui.colors.muted, marauth.language:Get("builder.panel.inspect.loading"), marauth.language:Get("builder.panel.inspect.fetching"))
    end

    EDITOR.inspectSerial = (EDITOR.inspectSerial or 0) + 1
    self.requestID = EDITOR.inspectSerial
    self.pendingInspection = table.Copy(target)
    self.nextInspection = math.max(RealTime() + 0.08, (EDITOR.lastInspectRequest or 0) + 0.3)
end

--- Inspects a selection of several objects as one: the server answers with the settings they share, and applying sends the change to every one of them.
---@param targets table Selected targets, as `EDITOR:GetTargets` returns them.
function PANEL:InspectMany(targets)
    local keys = {}
    for index, target in ipairs(targets) do
        keys[index] = target.collection .. ":" .. target.id
    end

    local key = "selection:" .. table.concat(keys, ",")

    if ( self.targetKey != key ) then
        self.bApplying = false
        self.applyRequestID = nil
        self.targetKey = key
        self.scroll:GetVBar():SetScroll(0)
        self.fields = {}
        self.fieldHost:Clear()
        self.fieldHost:SetTall(0)
        EDITOR.inspection = nil
        self.deferredInspection = nil
        self:ShowSubject("spinner", ui.colors.muted, marauth.language:Get("builder.panel.inspect.loading"), marauth.language:GetPlural("builder.panel.inspect.fetching_many", #targets))
    end

    self.multiTargets = targets
    EDITOR.inspectSerial = (EDITOR.inspectSerial or 0) + 1
    self.requestID = EDITOR.inspectSerial
    self.pendingInspection = { many = targets }
    self.nextInspection = math.max(RealTime() + 0.08, (EDITOR.lastInspectRequest or 0) + 0.3)
end

function PANEL:Think()
    self:UpdateZoneActions()
    self:SyncBoundsPreview()

    if ( !self.pendingInspection or RealTime() < self.nextInspection ) then
        return
    end

    local target = self.pendingInspection
    self.pendingInspection = nil
    EDITOR.lastInspectRequest = RealTime()

    if ( target.many ) then
        local references = {}
        for index, reference in ipairs(target.many) do
            references[index] = { collection = reference.collection, id = reference.id }
        end

        net.Start("marauth.builder.editor.inspect_many")
            net.WriteUInt(self.requestID, 32)
            net.WriteTable(references)
        net.SendToServer()

        return
    end

    net.Start("marauth.builder.editor.inspect")
        net.WriteUInt(self.requestID, 32)
        net.WriteString(target.collection)
        net.WriteString(target.id)
    net.SendToServer()
end

function PANEL:ResizeFieldHost()
    local tall = 0

    for _, field in pairs(self.fields) do
        if ( field:IsVisible() ) then
            local _, top, _, bottom = field:GetDockMargin()
            tall = tall + field:GetTall() + top + bottom
        end
    end

    self.fieldHost:SetTall(tall)
    self.scroll:InvalidateLayout()
end

function PANEL:ReceiveInspection(requestID, payload)
    if ( requestID != self.requestID or !istable(payload) ) then
        return
    end

    if ( payload.error ) then
        self:ShowEmpty(tostring(marauth.language:Translate(payload.error)))
        EDITOR.inspection = nil
        self:UpdateApplyState()
        return
    end

    local bMany = payload.collection == "selection"
    if ( bMany != (self.multiTargets != nil) or !bMany and payload.collection .. ":" .. payload.id != self.targetKey ) then
        return
    end

    if ( EDITOR.inspection ) then
        for _, field in pairs(self.fields) do
            if ( field.bDirty ) then
                self.deferredInspection = payload

                if ( EDITOR.inspection.token != payload.token or EDITOR.inspection.guardToken != payload.guardToken ) then
                    EDITOR:SetStatus(marauth.language:Get("builder.panel.inspect.changed_elsewhere"), false)
                end

                return
            end
        end
    end

    EDITOR.inspection = payload
    local record = EDITOR:GetRecord(payload.collection, payload.id)
    local glyph, color = "entity", ui.colors.muted

    if ( record ) then
        glyph, color = ui.GetRecordGlyph(record)
    end

    if ( bMany ) then
        self:ShowSubject("info", ui.colors.accent, marauth.language:GetPlural("builder.panel.inspect.selected", payload.count or #self.multiTargets), marauth.language:Get("builder.panel.inspect.apply_all"))
    else
        self:ShowSubject(glyph, color, tostring(record and (marauth.language:Translate(record.name) or record.class) or payload.type or payload.id), tostring(record and marauth.language:Translate(record.creatorName) or marauth.language:Get("builder.panel.inspect.authored")))
    end
    local used = {}
    local tall = 0
    local previousCategory

    for index, definition in ipairs(payload.fields or {}) do
        if ( !isstring(definition.id) or !isstring(definition.type) ) then
            continue
        end

        local field = self.fields[definition.id]

        if ( !IsValid(field) or field.definition.type != definition.type ) then
            if ( IsValid(field) ) then
                field:Remove()
            end

            field = self.fieldHost:Add("marauth.builder.editor.field")
            field:SetDefinition(definition, self)
            self.fields[definition.id] = field
        end

        field:SetVisible(true)
        field:SetZPos(index)
        field.definition = definition
        field.bMixed = bMany and payload.mixed and payload.mixed[definition.id] == true or nil

        if ( !field:HasEditedFocus() ) then
            field:SetValue((payload.values or {})[definition.id])
        end

        if ( definition.type != "typed_map" ) then
            field:SetTall(ScreenScale(11))
        end

        local category = definition.category or "Properties"
        local margin = previousCategory and previousCategory != category and ScreenScale(3) or 0
        field:DockMargin(0, margin, 0, ScreenScale(1))
        previousCategory = category
        tall = tall + field:GetTall() + ScreenScale(1) + margin
        used[definition.id] = true
    end

    for id, field in pairs(self.fields) do
        if ( !used[id] ) then
            field:SetVisible(false)
            field:SetTall(0)
        end
    end

    self.fieldHost:SetTall(tall)
    self:SyncBoundsPreview()
end

--- Returns only the explicit bounds draft associated with this inspector's selected component.
---@return table|nil
function PANEL:GetBoundsPreview()
    local draft = EDITOR.draft
    local target = draft and draft.targets and draft.targets[1]

    if ( draft and draft.bBoundsPreview and draft.action == "update" and #draft.targets == 1 and target.collection .. ":" .. target.id == self.targetKey ) then
        return draft
    end
end

--- Shows clean geometry fields from the draft while leaving focused or edited values intact.
function PANEL:SyncBoundsPreview()
    local draft = self:GetBoundsPreview()
    local inspection = EDITOR.inspection

    for _, id in ipairs({ "mins", "maxs" }) do
        local field = self.fields[id]

        if ( !IsValid(field) or !field:IsVisible() or field:HasEditedFocus() ) then
            continue
        end

        local value = draft and draft.values[id]

        if ( value != nil ) then
            if ( !field.bPreviewValue or field.previewValue != value ) then
                field:SetValue(value)
                field.bPreviewValue = true
                field.previewValue = value
            end
        elseif ( field.bPreviewValue and inspection ) then
            field:SetValue((inspection.values or {})[id])
        end
    end

    self:UpdateApplyState()
end

function PANEL:UpdateApplyState()
    local bDirty = false

    for _, field in pairs(self.fields) do
        if ( field:IsVisible() and field.bDirty and !field.definition.readOnly ) then
            bDirty = true
            break
        end
    end

    local inspection = EDITOR.inspection
    local draft = self:GetBoundsPreview()
    local bPreviewChanged = draft and draft.bChanged
    local bUpdateDisabled = inspection and inspection.operations and inspection.operations.update == false
    self.apply:SetLocked(!bDirty and !bPreviewChanged or !inspection or bUpdateDisabled or self.bApplying or EDITOR.pendingOperation != nil or EDITOR.submittedPreview != nil)
    self.revert:SetLocked(!bDirty or self.bApplying or EDITOR.submittedPreview != nil)
end

function PANEL:ApplyChanges()
    local inspection = EDITOR.inspection
    local draft = self:GetBoundsPreview()
    self:UpdateApplyState()

    if ( !inspection or self.apply:GetLocked() ) then
        if ( draft and !inspection ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.inspect.preview_wait"), false)
        end

        return false
    end

    local target = draft and draft.targets[1]

    if ( target and (target.token != inspection.token or target.guardToken and target.guardToken != inspection.guardToken) ) then
        EDITOR:SetStatus(marauth.language:Get("builder.panel.inspect.versions"), false)
        return false
    end

    local values = draft and table.Copy(draft.values) or {}
    local revisions = {}

    for id, field in pairs(self.fields) do
        if ( !field:IsVisible() or !field.bDirty or field.definition.readOnly ) then
            continue
        end

        local value, reason = field:ReadValue()

        if ( reason ) then
            EDITOR:SetStatus(reason, false)
            return false
        end

        values[id] = value
        revisions[id] = field.editRevision or 0
    end

    if ( draft ) then
        for _, axis in ipairs({ "x", "y", "z" }) do
            if ( values.mins[axis] >= values.maxs[axis] ) then
                EDITOR:SetStatus(marauth.language:Get("builder.panel.inspect.min_max"), false)
                return false
            end
        end
    end

    local bAccepted, requestID

    if ( draft ) then
        draft.values = values
        draft.bChanged = true
        bAccepted, requestID = EDITOR:CommitDraft()
    elseif ( self.multiTargets ) then
        bAccepted, requestID = EDITOR:SendOperation("update", values, EDITOR:GetTargets())
    else
        bAccepted, requestID = EDITOR:SendOperation("update", values, {{
            collection = inspection.collection,
            id = inspection.id,
            token = inspection.token,
            guardToken = inspection.guardToken,
        }}, inspection.guards)
    end

    if ( !bAccepted ) then
        self:UpdateApplyState()
        return false
    end

    if ( draft ) then
        for _, id in ipairs({ "mins", "maxs" }) do
            local field = self.fields[id]

            if ( IsValid(field) and field:IsVisible() and !field.definition.readOnly ) then
                if ( !field.bDirty ) then
                    field:SetValue(values[id])
                end

                field.bDirty = true
                field.bPreviewValue = false
                field.previewValue = nil
                revisions[id] = field.editRevision or 0
            end
        end
    end

    self.apply:SetLocked(true)
    self.bApplying = true
    self.applyRequestID = requestID
    self.applyRevisions = revisions
    self.revert:SetLocked(true)

    return true, requestID
end

function PANEL:RevertChanges()
    if ( self.bApplying ) then
        return
    end

    local inspection = self.deferredInspection or EDITOR.inspection

    if ( !inspection ) then
        return
    end

    EDITOR.inspection = inspection
    self.deferredInspection = nil

    for id, field in pairs(self.fields) do
        if ( field:IsVisible() ) then
            field:SetValue((inspection.values or {})[id])
        end
    end

    self:SyncBoundsPreview()
end

function PANEL:MarkApplied()
    self.bApplying = false
    self.applyRequestID = nil
    self.deferredInspection = nil

    for id, field in pairs(self.fields) do
        if ( self.applyRevisions and self.applyRevisions[id] == (field.editRevision or 0) ) then
            field.bDirty = false
        end
    end

    self.applyRevisions = nil
    self:InspectSelection()
end

vgui.Register("marauth.builder.editor.inspector", PANEL, "EditablePanel")

local ENVIRONMENT = {}

function ENVIRONMENT:Init()
    self.fields = {}
    self.subject = self:Add("marauth.builder.editor.subject")
    self.subject:Dock(TOP)
    self.subject:DockMargin(0, 0, 0, ScreenScale(2))
    self.subject:SetSubject("info", ui.colors.accent, marauth.language:Get("builder.panel.environment.title"), game.GetMap())
    self.footer = self:Add("EditablePanel")
    self.footer:Dock(BOTTOM)
    self.footer:SetTall(ScreenScale(12))

    self.apply = ui.Action(self.footer, marauth.language:Get("builder.panel.action.apply"), function()
        self:ApplyChanges()
    end, "apply")

    self.apply.glyphColor = ui.colors.success
    self.apply:Dock(LEFT)

    self.revert = ui.Action(self.footer, marauth.language:Get("builder.panel.action.revert"), function()
        self:RevertChanges()
    end, "undo")

    self.revert:Dock(RIGHT)
    self.scroll = ui.StyleScroll(self:Add("DScrollPanel"))
    self.scroll:Dock(FILL)
    self.fieldHost = self.scroll:Add("EditablePanel")
    self.fieldHost:Dock(TOP)

    for index, definition in ipairs(BUILDER.environmentFields) do
        local field = self.fieldHost:Add("marauth.builder.editor.field")
        field:SetDefinition(definition, self)
        field:SetZPos(index)
        self.fields[definition.id] = field
    end

    self:ResizeFieldHost()
    self:LoadValues()
end

--- Shows the live values, keeping edits in progress unless the server now holds exactly what was typed.
function ENVIRONMENT:LoadValues()
    local values = BUILDER:GetEnvironment()
    self.loaded = values

    for id, field in pairs(self.fields) do
        local value = values[id]
        local current = field.bDirty and field:ReadValue()

        if ( !field.bDirty or current == value or current == "" and value == nil ) then
            field:SetValue(value)
        end
    end

    self:UpdateApplyState()
end

function ENVIRONMENT:Think()
    if ( BUILDER:GetEnvironment() != self.loaded ) then
        self:LoadValues()
    end
end

function ENVIRONMENT:ResizeFieldHost()
    local tall = 0

    for _, field in pairs(self.fields) do
        local _, top, _, bottom = field:GetDockMargin()
        tall = tall + field:GetTall() + top + bottom
    end

    self.fieldHost:SetTall(tall)
    self.scroll:InvalidateLayout()
end

function ENVIRONMENT:UpdateApplyState()
    local bDirty = false

    for _, field in pairs(self.fields) do
        bDirty = bDirty or field.bDirty
    end

    self.apply:SetLocked(!bDirty)
    self.revert:SetLocked(!bDirty)
end

--- Sends the edited fields as one change, which undo and History treat like any other edit.
function ENVIRONMENT:ApplyChanges()
    local values = {}

    for id, field in pairs(self.fields) do
        if ( field.bDirty ) then
            local value, reason = field:ReadValue()

            if ( reason ) then
                EDITOR:SetStatus(reason, false)
                return
            end

            values[id] = value
        end
    end

    if ( next(values) ) then
        BUILDER:SendAction("environment_update", { values = values })
    end
end

function ENVIRONMENT:RevertChanges()
    local values = BUILDER:GetEnvironment()

    for id, field in pairs(self.fields) do
        field:SetValue(values[id])
    end

    self:UpdateApplyState()
end

vgui.Register("marauth.builder.editor.environment", ENVIRONMENT, "EditablePanel")

net.Receive("marauth.builder.editor.inspect", function()
    local requestID = net.ReadUInt(32)
    local payload = net.ReadTable()

    if ( IsValid(EDITOR.frame) and IsValid(EDITOR.frame.inspector) ) then
        EDITOR.frame.inspector:ReceiveInspection(requestID, payload)
    end
end)
