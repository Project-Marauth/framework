--- The Hammer window furniture around the World Editor's views: title bar, menu bar, toolbar, tool strip and status bar.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor
local ui = EDITOR.panelUI

local TOOLBAR_LAYOUT = {
    "undo", "redo", "|",
    "copy", "paste", "duplicate", "delete", "|",
    "group", "ungroup", "ignore_groups", "|",
    "align", "transform", "prefab", "|",
    "frame_all", "|",
    "grid_smaller", "#grid", "grid_larger", "toggle_grid", "toggle_snap", "|",
    "#visibility", "help",
}
local TOOLSTRIP_LAYOUT = {
    "tool_select", "tool_move", "tool_rotate", "tool_resize", "|",
    "tool_magnify", "tool_camera", "|",
    "tool_zone", "tool_entity", "fit_room",
}
local DRAFT_SLIDE_SPEED = 16

local TITLEBAR = {}

function TITLEBAR:Init()
    self.title = marauth.language:Get("builder.panel.shell.title", game.GetMap())
    self.close = self:Add("marauth.builder.editor.tool")
    self.close:SetCommand("close")
end

function TITLEBAR:PerformLayout(w, h)
    self.close:SetPos(w - h - ScreenScale(1), 0)
    self.close:SetSize(h, h)
end

function TITLEBAR:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.faceDown)
    ui.DrawGlyph("hammer", h * 0.7, h / 2, math.floor(h * 0.72), ui.colors.accent)
    draw.SimpleText(self.title, "marauth.builder.editor.caption", h * 1.4, h / 2, ui.colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.builder.editor.titlebar", TITLEBAR, "EditablePanel")

local MENUTITLE = {}

function MENUTITLE:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetIsMenu(true)
    self:SetCursor("arrow")
end

function MENUTITLE:OnMousePressed(code)
    if ( code == MOUSE_LEFT ) then
        self:GetParent():ToggleMenu(self)
    end
end

function MENUTITLE:OnCursorEntered()
    self:GetParent():HoverTitle(self)
end

function MENUTITLE:Paint(w, h)
    local bOpen = self:GetParent().openTitle == self
    self.hoverFraction = ui.Damp(self.hoverFraction or 0, (self.Hovered or bOpen) and 1 or 0, 24)

    if ( self.hoverFraction > 0.02 ) then
        surface.SetAlphaMultiplier(self.hoverFraction)
        ui.Rect(0, 0, w, h, ui.colors.selected)
        surface.SetAlphaMultiplier(1)
    end

    draw.SimpleText(self.label, "marauth.builder.editor.menu", w / 2, h / 2, ui.colors.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    return true
end

vgui.Register("marauth.builder.editor.menutitle", MENUTITLE, "DButton")

local MENUBAR = {}

function MENUBAR:Init()
    self.titles = {}
end

--- Adds a top-level menu.
---@param label string
---@param build function Receives a fresh menu each time this title opens, so its contents are always current.
function MENUBAR:AddMenu(label, build)
    local title = self:Add("marauth.builder.editor.menutitle")
    title.label = label
    title.Build = build
    surface.SetFont("marauth.builder.editor.menu")
    title:SetWide(surface.GetTextSize(label) + ScreenScale(6))
    self.titles[#self.titles + 1] = title
end

function MENUBAR:OpenTitle(title)
    local menu = ui.Menu()
    title.Build(menu)
    local x, y = title:LocalToScreen(0, title:GetTall())
    menu:Open(x, y, false, title)
    self.openTitle = title
    self.openMenu = menu
end

function MENUBAR:ToggleMenu(title)
    if ( self.openTitle == title ) then
        CloseDermaMenus()
        self.openTitle = nil
        self.openMenu = nil
        return
    end

    self:OpenTitle(title)
end

--- Slides between menus while one is open, the way a Win32 menu bar behaves.
---@param title Panel
function MENUBAR:HoverTitle(title)
    if ( self.openTitle and self.openTitle != title ) then
        self:OpenTitle(title)
    end
end

function MENUBAR:Think()
    if ( self.openTitle and !IsValid(self.openMenu) ) then
        self.openTitle = nil
        self.openMenu = nil
    end
end

function MENUBAR:PerformLayout(_, h)
    local x = ScreenScale(1)

    for _, title in ipairs(self.titles) do
        title:SetPos(x, 0)
        title:SetTall(h)
        x = x + title:GetWide()
    end
end

function MENUBAR:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.face)
    ui.Rect(0, h - 1, w, 1, ui.colors.bevelDark)
end

vgui.Register("marauth.builder.editor.menubar", MENUBAR, "EditablePanel")

local SEPARATOR = {}

function SEPARATOR:Paint(w, h)
    local margin = math.floor(math.min(w, h) * 0.2)

    if ( w >= h ) then
        ui.Etch(margin, math.floor(h / 2) - 1, w - margin * 2, true)
    else
        ui.Etch(math.floor(w / 2) - 1, margin, h - margin * 2)
    end
end

vgui.Register("marauth.builder.editor.separator", SEPARATOR, "EditablePanel")

local GRIDBOX = {}

function GRIDBOX:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetCursor("hand")
end

function GRIDBOX:DoClick()
    EDITOR.frame:OpenGridMenu(self)
end

function GRIDBOX:OnCursorEntered()
    ui.SetHover(self, marauth.language:Get("builder.panel.grid.size"), "[ / ]", marauth.language:Get("builder.panel.grid.hint"))
end

function GRIDBOX:OnCursorExited()
    ui.ClearHover(self)
end

function GRIDBOX:Paint(w, h)
    ui.Sunken(0, 0, w, h, self.Hovered and ui.colors.wellHover or ui.colors.well)
    draw.SimpleText(tostring(EDITOR.grid or 16), "marauth.builder.editor.action", w * 0.42, h / 2, EDITOR.bSnap != false and ui.colors.text or ui.colors.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    ui.DrawGlyph("caret", w - h * 0.42, h / 2, math.floor(h * 0.5), ui.colors.muted)

    return true
end

vgui.Register("marauth.builder.editor.gridbox", GRIDBOX, "DButton")

local ZONEBAR = {}

function ZONEBAR:Init()
    self.template = ui.Action(self, marauth.language:Translate(EDITOR:GetZoneEntry().name), function()
        self:OpenTemplateMenu()
    end, "zone")

    self.template.editorHint = marauth.language:Get("builder.panel.zone.template_hint")
    self.name = self:Add("DTextEntry")
    ui.StyleEntry(self.name, marauth.language:Get("builder.panel.zone.name"))
    self.name:SetUpdateOnType(true)

    self.name.OnValueChange = function(_, value)
        EDITOR.zoneName = value
    end

    self.name.OnEnter = function()
        EDITOR:ApplyPreview()
    end
end

--- Offers the plain box and every box template the catalogue has delivered so far.
function ZONEBAR:OpenTemplateMenu()
    local menu = ui.Menu()
    local current = EDITOR:GetZoneEntry()
    local plain = { id = "zone:box", type = "zone_box", name = marauth.language:Get("builder.panel.zone.box"), category = "zones" }
    local choices = { plain }

    for _, entry in ipairs(EDITOR.catalogue or {}) do
        if ( entry.type == "zone_box" and entry.id != plain.id ) then
            choices[#choices + 1] = entry
        end
    end

    for _, entry in ipairs(choices) do
        local option = menu:AddOption(marauth.language:Translate(entry.name), function()
            EDITOR.zoneEntry = entry
            self.template:SetAction(marauth.language:Translate(entry.name))
            self:GetParent():InvalidateLayout()
        end)

        option:SetChecked(entry.id == current.id)
    end

    local x, y = self.template:LocalToScreen(0, self.template:GetTall())
    menu:Open(x, y, false, self.template)
end

--- Clears the name once a zone has taken it.
function ZONEBAR:ResetName()
    EDITOR.zoneName = nil
    self.name:SetText("")
end

function ZONEBAR:PerformLayout(w, h)
    local gap = ScreenScale(1)
    self.template:SetPos(0, 0)
    self.template:SetTall(h)
    local x = self.template:GetWide() + gap
    self.name:SetPos(x, 0)
    self.name:SetSize(math.max(1, w - x), h)
end

vgui.Register("marauth.builder.editor.zonebar", ZONEBAR, "EditablePanel")

local TOOLBAR = {}

function TOOLBAR:Init()
    self.items = {}
    self.commandButtons = {}
    self.draftFraction = 0
    self.zonebar = self:Add("marauth.builder.editor.zonebar")
    self.zonebar:SetVisible(false)

    for _, entry in ipairs(TOOLBAR_LAYOUT) do
        self:AddEntry(entry)
    end

    self.applyDraft = ui.Action(self, marauth.language:Get("builder.panel.command.apply_preview.label"), function()
        EDITOR:RunCommand("apply_preview")
    end, "apply")

    self.applyDraft.glyphColor = ui.colors.success
    self.applyDraft.editorHint = EDITOR:GetCommand("apply_preview").hint

    self.cancelDraft = ui.Action(self, marauth.language:Get("builder.panel.action.cancel"), function()
        EDITOR:RunCommand("cancel_preview")
    end, "cancel")

    self.cancelDraft.editorHint = EDITOR:GetCommand("cancel_preview").hint
end

--- Turns one toolbar layout entry into a button, a separator or a dedicated widget.
---@param entry string
function TOOLBAR:AddEntry(entry)
    local item

    if ( entry == "|" ) then
        item = self:Add("marauth.builder.editor.separator")
        item.bSeparator = true
    elseif ( entry == "#grid" ) then
        item = self:Add("marauth.builder.editor.gridbox")
        item.bGridBox = true
    elseif ( entry == "#visibility" ) then
        item = self:Add("marauth.builder.editor.tool")
        item.glyph = "eye"
        item.tooltip = marauth.language:Get("builder.panel.visibility")

        item.callback = function()
            EDITOR.frame:OpenVisibilityMenu(item)
        end
    else
        item = self:Add("marauth.builder.editor.tool")
        item:SetCommand(entry)
        self.commandButtons[#self.commandButtons + 1] = item
    end

    self.items[#self.items + 1] = item
end

--- Refreshes every button from the frame's command context and eases the draft actions in or out.
---@param context table
function TOOLBAR:Refresh(context)
    for _, button in ipairs(self.commandButtons) do
        button:Refresh(context)
    end

    local bZoneTool = EDITOR.tool == "zone"

    if ( self.zonebar:IsVisible() != bZoneTool ) then
        self.zonebar:SetVisible(bZoneTool)
    end

    local bDraft = EDITOR.draft != nil
    self.applyDraft:SetLocked(!bDraft or EDITOR.draft.bSubmitted == true)
    self.cancelDraft:SetLocked(!bDraft)
    local fraction = ui.Damp(self.draftFraction, bDraft and 1 or 0, DRAFT_SLIDE_SPEED)

    if ( fraction != self.draftFraction ) then
        self.draftFraction = fraction
        self:InvalidateLayout()
    end
end

function TOOLBAR:PerformLayout(w, h)
    local pad = ScreenScale(1)
    local size = h - pad * 2
    local x = ScreenScale(4)

    for _, item in ipairs(self.items) do
        local wide = size

        if ( item.bSeparator ) then
            wide = ScreenScale(3)
        elseif ( item.bGridBox ) then
            wide = ScreenScale(17)
        end

        item:SetPos(x, pad)
        item:SetSize(wide, size)
        x = x + wide + (item.bSeparator and 0 or math.max(1, ScreenScale(0.25)))
    end

    self.zonebar:SetPos(x + ScreenScale(2), pad)
    self.zonebar:SetSize(ScreenScale(120), size)
    local applyWide = self.applyDraft:GetWide()
    local cancelWide = self.cancelDraft:GetWide()
    local slide = (1 - self.draftFraction) * (applyWide + cancelWide + ScreenScale(6))
    self.cancelDraft:SetPos(w - cancelWide - ScreenScale(2) + slide, pad)
    self.cancelDraft:SetTall(size)
    self.applyDraft:SetPos(w - cancelWide - applyWide - ScreenScale(3) + slide, pad)
    self.applyDraft:SetTall(size)
    self.applyDraft:SetVisible(self.draftFraction > 0.01)
    self.cancelDraft:SetVisible(self.draftFraction > 0.01)
end

function TOOLBAR:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.face)
    ui.Rect(0, 0, w, 1, ui.colors.bevelLight)
    ui.Rect(0, h - 1, w, 1, ui.colors.bevelDark)
    ui.Gripper(ScreenScale(1.5), ScreenScale(1.5), h - ScreenScale(3))
end

vgui.Register("marauth.builder.editor.toolbar", TOOLBAR, "EditablePanel")

local TOOLSTRIP = {}

function TOOLSTRIP:Init()
    self.items = {}
    self.commandButtons = {}
    self.markerY = nil

    for _, entry in ipairs(TOOLSTRIP_LAYOUT) do
        local item

        if ( entry == "|" ) then
            item = self:Add("marauth.builder.editor.separator")
            item.bSeparator = true
        else
            item = self:Add("marauth.builder.editor.tool")
            item:SetCommand(entry)
            item.bFloatingCheck = true
            self.commandButtons[#self.commandButtons + 1] = item
        end

        self.items[#self.items + 1] = item
    end
end

--- Refreshes the tools and finds the one the sliding marker should rest on.
---@param context table
function TOOLSTRIP:Refresh(context)
    self.activeTool = nil

    for _, button in ipairs(self.commandButtons) do
        button:Refresh(context)

        if ( button.bChecked ) then
            self.activeTool = button
        end
    end
end

function TOOLSTRIP:PerformLayout(w)
    local pad = math.max(1, ScreenScale(0.5))
    local size = w - pad * 2
    local y = pad

    for _, item in ipairs(self.items) do
        local tall = item.bSeparator and ScreenScale(3) or size
        item:SetPos(pad, y)
        item:SetSize(size, tall)
        y = y + tall + (item.bSeparator and 0 or math.max(1, ScreenScale(0.25)))
    end
end

function TOOLSTRIP:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.face)
    ui.Rect(w - 1, 0, 1, h, ui.colors.bevelDark)
    local tool = self.activeTool

    if ( IsValid(tool) ) then
        local y = tool:GetY()
        self.markerY = ui.Damp(self.markerY or y, y, 26)
        ui.Sunken(tool:GetX(), math.floor(self.markerY), tool:GetWide(), tool:GetTall(), ui.colors.selected)
    else
        self.markerY = nil
    end
end

vgui.Register("marauth.builder.editor.toolstrip", TOOLSTRIP, "EditablePanel")

local STATUSBAR = {}

function STATUSBAR:Init()
    self.message = EDITOR.statusMessage or marauth.language:Get("builder.panel.status.default")
    self.messageState = EDITOR.bStatusSuccess
    self.messageAlpha = 1
    self.panes = {}
    self:SetMouseInputEnabled(true)
end

--- Fades the old message out and the new one in, so two lines never sit on top of each other.
---@param message string
---@param bSuccess? boolean
function STATUSBAR:SetMessage(message, bSuccess)
    if ( !ui.HasMotion() ) then
        self.message = message
        self.messageState = bSuccess
        return
    end

    self.queuedMessage = message
    self.queuedState = bSuccess
    self.bQueued = true
    self.flashAt = RealTime()
end

--- Shows a temporary line for the control under the cursor, or returns to the last message.
---@param hint? string
function STATUSBAR:SetHint(hint)
    self.hint = hint
end

function STATUSBAR:Think()
    if ( !self.bQueued ) then
        self.messageAlpha = ui.Damp(self.messageAlpha, 1, 16)
        return
    end

    self.messageAlpha = ui.Damp(self.messageAlpha, 0, 34)

    if ( self.messageAlpha < 0.04 ) then
        self.message = self.queuedMessage
        self.messageState = self.queuedState
        self.bQueued = false
    end
end

--- Describes the selection the way Hammer's status bar does.
---@return string
function STATUSBAR:GetSelectionText()
    local targets = EDITOR:GetTargets()
    local count = #targets

    if ( count == 0 ) then
        return marauth.language:Get("builder.panel.selection.none")
    end

    if ( count > 1 ) then
        return marauth.language:GetPlural("builder.panel.selection.objects", count)
    end

    local record = EDITOR:GetRecord(targets[1].collection, targets[1].id)

    return record and tostring(record.class or record.type or record.kind or marauth.language:Get("builder.panel.selection.object")) or marauth.language:GetPlural("builder.panel.selection.objects", 1)
end

--- Formats the selection's dimensions as width, length and height.
---@return string
function STATUSBAR:GetSizeText()
    local mins, maxs = EDITOR:GetSelectionBounds()

    if ( !mins ) then
        return ""
    end

    return marauth.language:Get("builder.panel.size.format", math.Round(maxs.x - mins.x), math.Round(maxs.y - mins.y), math.Round(maxs.z - mins.z))
end

--- Formats the world position under the cursor in the 2D view it is over.
---@return string
function STATUSBAR:GetCursorText()
    local cursor = EDITOR.cursorWorld

    if ( !cursor ) then
        return ""
    end

    return marauth.language:Get("builder.panel.status.cursor", math.Round(cursor.u), math.Round(cursor.v))
end

--- Formats the hovered view's magnification, or the field of view when that view is the 3D camera.
---@return string
function STATUSBAR:GetZoomText()
    local view = EDITOR.activeViewport

    if ( !IsValid(view) or view.kind == "perspective" ) then
        return marauth.language:Get("builder.panel.status.fov", EDITOR:GetCameraFOV())
    end

    return marauth.language:Get("builder.panel.status.zoom", string.format("%.2f", 1 / view:GetZoom()))
end

--- Summarises the layer, Safety Mode and last save.
---@return string
function STATUSBAR:GetSessionText()
    local state = BUILDER:GetState(LocalPlayer())
    return marauth.language:Get(state.safety and "builder.panel.status.session_on" or "builder.panel.status.session_off", BUILDER:GetLibraryName("layers", state.layer))
end

function STATUSBAR:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then
        return
    end

    local x = self:CursorPos()

    for _, pane in ipairs(self.panes) do
        if ( x >= pane.x and x < pane.x + pane.w and pane.OnClick ) then
            pane.OnClick()
            return
        end
    end
end

--- Sizes a status pane against the longest text it should expect, so a changing number never makes the bar jitter.
---@param id string
---@param template string
---@return number
local function PaneWidth(id, template)
    surface.SetFont("marauth.builder.editor.key")
    STATUSBAR.widths = STATUSBAR.widths or {}
    local key = id .. ScrW()

    if ( !STATUSBAR.widths[key] ) then
        STATUSBAR.widths[key] = surface.GetTextSize(template) + ScreenScale(4)
    end

    return STATUSBAR.widths[key]
end

--- Draws one sunken pane and records it so a click can find it.
---@param index number
---@param x number
---@param w number
---@param h number
---@param text string
---@param glyph? string
---@param OnClick? function
function STATUSBAR:DrawPane(index, x, w, h, text, glyph, OnClick)
    local pane = self.panes[index] or {}
    self.panes[index] = pane
    pane.x, pane.w, pane.OnClick = x, w, OnClick
    local top = math.max(1, ScreenScale(0.5))
    ui.Sunken(x, top, w, h - top * 2, ui.colors.dock)
    local inset = ScreenScale(1.5)

    if ( glyph ) then
        local size = math.floor(h * 0.56)
        ui.DrawGlyph(glyph, x + inset + size / 2, h / 2, size, ui.colors.muted)
        inset = inset + size + ScreenScale(1)
    end

    draw.SimpleText(text, "marauth.builder.editor.key", x + inset, h / 2, ui.colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function STATUSBAR:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.face)
    ui.Rect(0, 0, w, 1, ui.colors.bevelLight)
    local gap = math.max(1, ScreenScale(0.5))
    local glyphRoom = math.floor(h * 0.56) + ScreenScale(1)
    local snapWide = PaneWidth("snap", marauth.language:Get("builder.panel.status.snap_off", 1024)) + glyphRoom
    local zoomWide = PaneWidth("zoom", marauth.language:Get("builder.panel.status.zoom", "000.00"))
    local cursorWide = PaneWidth("cursor", marauth.language:Get("builder.panel.status.cursor", "-16384", "-16384")) + glyphRoom
    local sizeWide = PaneWidth("size", marauth.language:Get("builder.panel.size.format", 16384, 16384, 16384))
    local selectionWide = PaneWidth("selection", "prop_physics_multiplayer")
    local sessionWide = PaneWidth("session", marauth.language:Get("builder.panel.status.session_off", marauth.language:Get("builder.panel.status.sample_layer")))
    local x = w - gap - snapWide
    self:DrawPane(1, x, snapWide, h, marauth.language:Get(EDITOR.bSnap != false and "builder.panel.status.snap_on" or "builder.panel.status.snap_off", EDITOR.grid or 16), "snap", function()
        EDITOR:RunCommand("toggle_snap")
    end)

    x = x - gap - zoomWide
    self:DrawPane(2, x, zoomWide, h, self:GetZoomText())
    x = x - gap - cursorWide
    self:DrawPane(3, x, cursorWide, h, self:GetCursorText(), "frame")
    x = x - gap - sizeWide
    self:DrawPane(4, x, sizeWide, h, self:GetSizeText())
    x = x - gap - selectionWide
    self:DrawPane(5, x, selectionWide, h, ui.Truncate(self:GetSelectionText(), "marauth.builder.editor.key", selectionWide - ScreenScale(3)))
    x = x - gap - sessionWide
    self:DrawPane(6, x, sessionWide, h, ui.Truncate(self:GetSessionText(), "marauth.builder.editor.key", sessionWide - ScreenScale(3)))
    self:PaintMessage(x - gap, h)
end

--- Paints the status line, with a dot that colours and pulses when an edit lands or fails.
---@param w number
---@param h number
function STATUSBAR:PaintMessage(w, h)
    local text = marauth.language:Translate(self.hint or self.message)
    local state = !self.hint and self.messageState or nil
    local color = ui.colors.muted

    if ( state == true ) then
        color = ui.colors.success
    elseif ( state == false ) then
        color = ui.colors.failure
    end

    local flash = 1 - ui.Progress(self.flashAt, 0.6)
    local size = math.floor(h * 0.3 + flash * h * 0.2)
    marauth.render.DrawCircle(ScreenScale(3), h / 2, size, color)
    local alpha = self.hint and 1 or self.messageAlpha
    surface.SetAlphaMultiplier(alpha)
    local available = w - ScreenScale(7)
    draw.SimpleText(ui.Truncate(text, "marauth.builder.editor.caption", available), "marauth.builder.editor.caption", ScreenScale(6), h / 2, ui.colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    surface.SetAlphaMultiplier(1)
end

vgui.Register("marauth.builder.editor.statusbar", STATUSBAR, "EditablePanel")

--- Fills the menu bar. Each entry builds its menu when it opens, so grid sizes, visibility and availability are always current.
---@param bar Panel
function ui.BuildMenuBar(bar)
    bar:AddMenu(marauth.language:Get("builder.panel.menubar.file"), function(menu)
        menu:AddCommand("save_status")
        menu:AddCommand("refresh")
        menu:AddSpacer()
        menu:AddCommand("close")
    end)

    bar:AddMenu(marauth.language:Get("builder.panel.menubar.edit"), function(menu)
        menu:AddCommand("undo")
        menu:AddCommand("redo")
        menu:AddSpacer()
        menu:AddCommand("copy")
        menu:AddCommand("paste")
        menu:AddCommand("duplicate")
        menu:AddCommand("delete")
        menu:AddCommand("drop_to_surface")
        menu:AddSpacer()
        menu:AddCommand("clear_selection")
        menu:AddCommand("properties")
    end)

    bar:AddMenu(marauth.language:Get("builder.panel.menubar.map"), function(menu)
        menu:AddCommand("environment_properties")
        menu:AddSpacer()
        menu:AddCommand("toggle_snap")
        menu:AddCommand("toggle_surface_snap")
        menu:AddCommand("toggle_grid")
        menu:AddSpacer()
        menu:AddCommand("grid_smaller")
        menu:AddCommand("grid_larger")
        EDITOR.frame:FillGridMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.grid.size")))
    end)

    bar:AddMenu(marauth.language:Get("builder.panel.menubar.view"), function(menu)
        menu:AddCommand("view_top")
        menu:AddCommand("view_side")
        menu:AddCommand("view_front")
        menu:AddCommand("view_camera")
        menu:AddSpacer()
        menu:AddCommand("maximize")
        menu:AddCommand("frame_all")
        menu:AddCommand("frame_ortho")
        menu:AddCommand("frame_camera")
        menu:AddCommand("toggle_fullbright")
        EDITOR.frame:FillCameraFOVMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.menu.camera_fov")))
        menu:AddSpacer()
        menu:AddCommand("hide_selection")
        menu:AddCommand("hide_other_zones")
        menu:AddCommand("show_hidden")
        EDITOR.frame:FillVisibilityMenu(menu:AddSubMenu(marauth.language:Get("builder.panel.visibility")))
        menu:AddSpacer()
        menu:AddCommand("toggle_animations")
    end)

    bar:AddMenu(marauth.language:Get("builder.panel.menubar.tools"), function(menu)
        menu:AddCommand("tool_select")
        menu:AddCommand("tool_move")
        menu:AddCommand("tool_rotate")
        menu:AddCommand("tool_resize")
        menu:AddCommand("tool_zone")
        menu:AddCommand("tool_magnify")
        menu:AddCommand("tool_camera")
        menu:AddCommand("tool_entity")
        menu:AddSpacer()
        menu:AddCommand("group")
        menu:AddCommand("ungroup")
        menu:AddCommand("rename_group")
        menu:AddCommand("ignore_groups")
        menu:AddSpacer()
        menu:AddCommand("transform")
        menu:AddCommand("snap_selection")
        local alignMenu, alignOption = menu:AddSubMenu(marauth.language:Get("builder.panel.menu.align"))
        alignOption:SetDetails("align")
        alignOption:SetEnabled(EDITOR:GetCommand("align").IsEnabled(EDITOR:GetCommandContext()))
        EDITOR.frame:FillAlignMenu(alignMenu)
        menu:AddCommand("fit_room")
        menu:AddCommand("prefab")
    end)

    bar:AddMenu(marauth.language:Get("builder.panel.menubar.help"), function(menu)
        menu:AddCommand("help")
    end)
end
