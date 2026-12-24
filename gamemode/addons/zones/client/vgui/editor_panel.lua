DEFINE_BASECLASS("DFrame")

local PANEL = {}
local EDITOR = marauth.zone.editor

local function PaintAction(button, width, height)
    button.hoverFraction = Lerp(math.Clamp(FrameTime() * 12, 0, 1), button.hoverFraction or 0, button:IsHovered() and button:IsEnabled() and 1 or 0)
    local fraction = button.hoverFraction
    marauth.render.Draw(0, ScreenScale(2), height - 1, width * (0.24 + fraction * 0.76), 1, ColorAlpha(MARAUTH_COLOR_WHITE, 25 + fraction * 85))

    if ( fraction > 0.01 ) then
        marauth.render.Draw(0, 0, ScreenScale(3), 1, height - ScreenScale(6), ColorAlpha(MARAUTH_COLOR_WHITE, fraction * 210))
    end

    EDITOR:DrawTextShadow(button:GetText(), "marauth.zone.editor.body", ScreenScale(2) + fraction * ScreenScale(1), height / 2, button:IsEnabled() and ColorAlpha(MARAUTH_COLOR_WHITE, 190 + fraction * 65) or MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function AddAction(parent, label, callback)
    local button = parent:Add("DButton")
    button:Dock(TOP)
    button:DockMargin(0, 0, 0, ScreenScale(2))
    button:SetTall(ScreenScale(12))
    button:SetText(label)
    button:SetFont("marauth.zone.editor.body")
    button:SetTextColor(ColorAlpha(MARAUTH_COLOR_WHITE, 0))
    button.Paint = PaintAction
    button.DoClick = callback

    return button
end

local function AddHeading(parent, text)
    local label = parent:Add("DLabel")
    label:Dock(TOP)
    label:DockMargin(0, ScreenScale(4), 0, ScreenScale(2))
    label:SetFont("marauth.zone.editor.heading")
    label.zoneFont = "marauth.zone.editor.heading"
    label:SetTextColor(ColorAlpha(MARAUTH_COLOR_WHITE, 0))
    label:SetText(marauth.typography.LetterSpace(text))
    label:SetTall(ScreenScale(10))

    label.Paint = function(heading, _, height)
        EDITOR:DrawTextShadow(heading:GetText(), heading.zoneFont, 0, height / 2, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    return label
end

function PANEL:Init()
    self:SetSize(math.min(ScreenScale(155), ScrW() * 0.46), ScrH() - ScreenScale(16))
    self:SetPos(ScrW() - self:GetWide() - ScreenScale(8), ScreenScale(8))
    self:SetTitle("")
    self:ShowCloseButton(false)
    self.btnMinim:SetVisible(false)
    self.btnMaxim:SetVisible(false)
    self:SetSizable(true)
    self:SetDeleteOnClose(true)
    self:SetPaintShadow(false)
    self:SetBackgroundBlur(false)
    self:DockPadding(ScreenScale(5), ScreenScale(33), ScreenScale(5), ScreenScale(5))

    self.zoneRows = {}
    self.propertyRows = { flags = {}, data = {} }
    self.scroll = self:Add("DScrollPanel")
    self.scroll:Dock(FILL)
    local scrollBar = self.scroll:GetVBar()
    scrollBar:SetWide(ScreenScale(4))
    scrollBar:SetHideButtons(true)

    scrollBar.Paint = function()
        return
    end

    scrollBar.btnGrip.Paint = function(button, width, height)
        marauth.render.Draw(0, 0, 0, width, height, button:IsHovered() and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_10)
    end

    self.mode = AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.mode"))
    self.contextHint = AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.contextHint.title"))
    self.contextHint:SetFont("marauth.zone.editor.body")
    self.contextHint.zoneFont = "marauth.zone.editor.body"
    self.contextHint:SetText(marauth.language:Get("zones.editor.panel.contextHint.body"))

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.close"), function()
        EDITOR:Close()
    end)

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.settings"), function()
        EDITOR:ConfigureSettings()
    end)

    AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.saved"))
    self.search = self.scroll:Add("DTextEntry")
    self.search:Dock(TOP)
    self.search:DockMargin(0, 0, 0, ScreenScale(2))
    self.search:SetTall(ScreenScale(12))
    marauth.builder.creativeUI.StyleEntry(self.search, marauth.language:Get("zones.editor.panel.search"))
    self.search:SetFont("marauth.zone.editor.body")

    self.search.OnChange = function()
        self:RefreshZoneRows()
    end

    self.zoneList = self.scroll:Add("DPanel")
    self.zoneList:Dock(TOP)
    self.zoneList:SetPaintBackground(false)

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.selectLook"), function()
        EDITOR:SelectLookTarget()
    end)

    AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.draft"))
    self.typeChoice = self.scroll:Add("DComboBox")
    self.typeChoice:Dock(TOP)
    self.typeChoice:DockMargin(0, 0, 0, ScreenScale(2))
    self.typeChoice:SetTall(ScreenScale(12))
    self.typeChoice:SetFont("marauth.zone.editor.body")
    self.typeChoice:SetTextColor(ColorAlpha(MARAUTH_COLOR_WHITE, 0))

    self.typeChoice.Paint = function(choice, width, height)
        marauth.render.Draw(0, 0, height - 1, width, 1, choice:IsHovered() and MARAUTH_COLOR_WHITE_60 or MARAUTH_COLOR_WHITE_10)
        EDITOR:DrawTextShadow(choice:GetValue() != "" and choice:GetValue() or marauth.language:Get("zones.editor.panel.chooseType"), "marauth.zone.editor.body", ScreenScale(2), height / 2, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    self.typeChoice.DropButton.Paint = function(_, width, height)
        EDITOR:DrawTextShadow("v", "marauth.zone.editor.body", width / 2, height / 2, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    self.typeChoice.OnMenuOpened = function(_, menu)
        local ui = marauth.builder.creativeUI
        ui.StyleMenu(menu)

        for _, option in ipairs(menu:GetCanvas():GetChildren()) do
            if ( option.GetText ) then
                ui.StyleMenuOption(option, option:GetText())
            end
        end

        EDITOR:TrackDialog(menu)
    end

    for _, typeName in ipairs(EDITOR:GetSortedTypes()) do
        self.typeChoice:AddChoice(EDITOR:GetTypeLabel(typeName), typeName)
    end

    self.typeChoice.OnSelect = function(_, _, _, typeName)
        if ( !self.bRefreshing ) then
            EDITOR:SetDraftType(typeName)
        end
    end

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.newZone"), function()
        local _, typeName = self.typeChoice:GetSelected()
        EDITOR:BeginNew(typeName or "box")
    end)

    self.nameAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.name"), function()
        EDITOR:PromptName()
    end)

    self.priorityAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.priority"), function()
        EDITOR:PromptPriority()
    end)

    self.layerAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.layer"), function()
        if ( !EDITOR:GetDraft() ) then
            return
        end

        local menu = EDITOR:CreateMenu()
        for _, layer in ipairs(marauth.builder:GetLayers()) do
            local layerID = layer.id
            menu:AddOption(layer.name or layerID, function()
                EDITOR.draft.layer = layerID

                if ( !EDITOR.draft.id ) then
                    marauth.builder:SendAction("layer_select", { id = layerID })
                end

                EDITOR:MarkDirty()
            end)
        end

        menu:Open()
    end)

    self.geometry = AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.geometry"))
    self.geometry.zoneFont = "marauth.zone.editor.body"

    self.originAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.originLook"), function()
        EDITOR:CaptureOrigin("look")
    end)

    self.playerOriginAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.originStanding"), function()
        EDITOR:CaptureOrigin("player")
    end)

    self.radiusAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.radius"), function()
        EDITOR:PromptRadius()
    end)

    self.cornerAAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.cornerA"), function()
        EDITOR:CaptureBoxCorner("A", "look")
    end)

    self.cornerBAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.cornerB"), function()
        EDITOR:CaptureBoxCorner("B", "look")
    end)

    self.roomAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.guessRoom"), function()
        EDITOR:GuessBoxFromRoom()
    end)

    self.resetAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.resetBox"), function()
        EDITOR:ResetBoxAroundPlayer()
    end)

    AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.grid"))

    self.gridAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.gridSnap"), function()
        EDITOR:ToggleGridSnap()
    end)

    self.gridSizeAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.gridSize"), function()
        EDITOR:PromptForText(marauth.language:Get("zones.editor.prompt.grid.title"), marauth.language:Get("zones.editor.prompt.grid.body"), tostring(EDITOR:GetGridSnapSize()), function(value)
            EDITOR:SetGridSnapSize(tonumber(value))
        end)
    end)

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.snapDraft"), function()
        EDITOR:SnapDraftToGrid()
    end)

    AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.flags"))

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.addFlag"), function()
        EDITOR:OpenPropertyMenu("flags")
    end)

    self.flagsList = self.scroll:Add("DPanel")
    self.flagsList:Dock(TOP)
    self.flagsList:SetPaintBackground(false)

    AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.data"))

    AddAction(self.scroll, marauth.language:Get("zones.editor.panel.addData"), function()
        EDITOR:OpenPropertyMenu("data")
    end)

    self.dataList = self.scroll:Add("DPanel")
    self.dataList:Dock(TOP)
    self.dataList:SetPaintBackground(false)

    self.status = AddHeading(self.scroll, marauth.language:Get("zones.editor.panel.noDraft"))

    self.saveAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.save"), function()
        EDITOR:SaveDraft()
    end)

    self.duplicateAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.duplicate"), function()
        EDITOR:DuplicateSelected()
    end)

    self.teleportAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.teleport"), function()
        EDITOR:TeleportSelected()
    end)

    self.deleteAction = AddAction(self.scroll, marauth.language:Get("zones.editor.panel.delete"), function()
        EDITOR:DeleteSelected()
    end)

    self:RefreshContents()
end

function PANEL:Paint(width, height)
    local textX = ScreenScale(48)
    EDITOR:DrawTextShadow(string.format("%02d", #EDITOR:GetZones()), "marauth.zone.editor.ghost", ScreenScale(5), ScreenScale(3), MARAUTH_COLOR_WHITE_10, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    EDITOR:DrawTextShadow(marauth.typography.LetterSpace(marauth.language:Get("zones.editor.panel.title")), "marauth.zone.editor.title", textX, ScreenScale(7), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    EDITOR:DrawTextShadow(marauth.language:Get("zones.editor.panel.subtitle"), "marauth.zone.editor.body", textX, ScreenScale(23), MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    marauth.render.Draw(0, textX, ScreenScale(31), width - textX - ScreenScale(5), 1, MARAUTH_COLOR_WHITE_20)
end

function PANEL:OnClose()
    if ( !self.bSilentClose ) then
        EDITOR:Close()
    end
end

function PANEL:UpdateContextState(bEnabled)
    self:SetAlpha(bEnabled and 255 or 100)
end

--- Updates reusable zone rows in place and preserves the scroll position.
function PANEL:RefreshZoneRows()
    local query = string.lower(self.search:GetValue() or "")
    local present = {}
    local visibleCount = 0
    local zones = EDITOR:GetZones()

    for i = 1, #zones do
        local zone = zones[i]
        local text = tostring(zone.name) .. " " .. tostring(zone.type) .. " " .. tostring(zone.owner) .. " " .. tostring(zone.layer)
        local bVisible = query == "" or string.find(string.lower(text), query, 1, true) != nil
        local row = self.zoneRows[zone.id]

        if ( !IsValid(row) ) then
            local recordID = zone.id
            row = AddAction(self.zoneList, "", function()
                EDITOR:LoadZone(recordID)
            end)

            self.zoneRows[zone.id] = row
        end

        row:SetZPos(i)
        row:SetVisible(bVisible)
        row:SetText((EDITOR.selectedId == zone.id and "> " or "") .. zone.name .. " / " .. zone.type)
        row:SetTooltip(marauth.language:Get("zones.editor.panel.row.tooltip", zone.id, tostring(zone.owner), tostring(zone.layer)))
        present[zone.id] = true

        if ( bVisible ) then
            visibleCount = visibleCount + 1
        end
    end

    for id, row in pairs(self.zoneRows) do
        if ( !present[id] ) then
            if ( IsValid(row) ) then
                row:Remove()
            end

            self.zoneRows[id] = nil
        end
    end

    self.zoneList:SetTall(visibleCount * ScreenScale(14))
    self.zoneList:InvalidateLayout(true)
end

function PANEL:RefreshProperties(kind, parent)
    local rows = EDITOR:GetPropertyRows(kind)
    local present = {}

    for i = 1, #rows do
        local data = rows[i]
        local row = self.propertyRows[kind][data.key]

        if ( !IsValid(row) ) then
            local propertyKey = data.key
            row = AddAction(parent, "", function()
                EDITOR:OpenPropertyMenu(kind, propertyKey)
            end)

            self.propertyRows[kind][data.key] = row
        end

        row:SetZPos(i)
        row:SetText(marauth.language:Get("zones.editor.property_row", data.key, data.formatted))
        row:SetTooltip(marauth.language:Get("zones.editor.property_tip", data.valueType, data.formatted))
        present[data.key] = true
    end

    for key, row in pairs(self.propertyRows[kind]) do
        if ( !present[key] ) then
            if ( IsValid(row) ) then
                row:Remove()
            end

            self.propertyRows[kind][key] = nil
        end
    end

    parent:SetTall(#rows * ScreenScale(14))
    parent:InvalidateLayout(true)
end

--- Refreshes draft text and controls without rebuilding the scrolling content.
function PANEL:RefreshContents()
    if ( !IsValid(self.search) ) then
        return
    end

    self.bRefreshing = true
    self:RefreshZoneRows()
    local draft = EDITOR:GetDraft()
    local bDraft = istable(draft)
    local bBox = bDraft and draft.type == "box"

    if ( bDraft ) then
        for index, typeName in pairs(self.typeChoice.Data) do
            if ( typeName == draft.type ) then
                self.typeChoice:ChooseOptionID(index) break
            end
        end
    end

    self.nameAction:SetText(marauth.language:Get("zones.editor.name_value", bDraft and draft.name or marauth.language:Get("zones.editor.name_fallback")))
    self.priorityAction:SetText(marauth.language:Get("zones.editor.priority_value", tostring(bDraft and draft.priority or 0)))
    self.layerAction:SetText(marauth.language:Get("zones.editor.layer_value", tostring(bDraft and draft.layer or marauth.builder:GetState(LocalPlayer()).layer or "base")))
    self.layerAction:SetEnabled(bDraft)
    self.geometry:SetText(string.upper(bDraft and EDITOR:GetTypeSummary(EDITOR:BuildPreviewZone()) or marauth.language:Get("zones.editor.choose_start")))
    self.originAction:SetVisible(bDraft and !bBox)
    self.playerOriginAction:SetVisible(bDraft and !bBox)
    self.radiusAction:SetVisible(bDraft and !bBox)
    self.radiusAction:SetText(marauth.language:Get("zones.editor.radius_value", tostring(bDraft and draft.radius or 0)))
    self.cornerAAction:SetVisible(bBox)
    self.cornerBAction:SetVisible(bBox)
    self.roomAction:SetVisible(bBox)
    self.resetAction:SetVisible(bBox)
    self.gridAction:SetText(marauth.language:Get("zones.editor.grid_snap_value", EDITOR:IsGridSnapEnabled() and marauth.language:Get("zones.common.on") or marauth.language:Get("zones.common.off")))
    self.gridSizeAction:SetText(marauth.language:Get("zones.editor.grid_size_value", EDITOR:GetGridSnapSize()))
    self.status:SetText(bDraft and (EDITOR:IsDirty() and marauth.language:Get("zones.editor.status.unsaved") or marauth.language:Get("zones.editor.status.ready")) or marauth.language:Get("zones.editor.status.none"))
    self.saveAction:SetEnabled(bDraft)
    self.nameAction:SetEnabled(bDraft)
    self.priorityAction:SetEnabled(bDraft)
    local bSaved = EDITOR:GetSelectedZone() != nil
    self.duplicateAction:SetEnabled(bSaved)
    self.teleportAction:SetEnabled(bSaved)
    self.deleteAction:SetEnabled(bSaved)
    self:RefreshProperties("flags", self.flagsList)
    self:RefreshProperties("data", self.dataList)
    self.bRefreshing = false
end

vgui.Register("marauth.zone.editor", PANEL, "DFrame")
