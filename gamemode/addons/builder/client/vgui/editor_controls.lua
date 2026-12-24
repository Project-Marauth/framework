--- Shared World Editor controls: buttons, tabs, splitters, menus, dialogs and the hint tooltip.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor
local ui = EDITOR.panelUI

local TOOLTIP_DELAY = 0.45
local TOOLTIP_FADE = 0.12
local MENU_OPEN_TIME = 0.12
local DIALOG_OPEN_TIME = 0.16
local truncated = {}

--- Shortens text to fit a width, caching the answer because it is asked for every frame.
---@param text string
---@param font string
---@param width number
---@return string
function ui.Truncate(text, font, width)
    local key = font .. "\0" .. width .. "\0" .. text
    local cached = truncated[key]

    if ( cached ) then
        return cached
    end

    surface.SetFont(font)
    local result = text

    if ( surface.GetTextSize(text) > width ) then
        local length = #text

        repeat
            length = length - 1
            result = string.sub(text, 1, length) .. "..."
        until ( length <= 0 or surface.GetTextSize(result) <= width )
    end

    if ( table.Count(truncated) > 512 ) then
        truncated = {}
    end

    truncated[key] = result

    return result
end

function ui.Spaced(text)
    return tostring(text or "")
end

function ui.StyleEntry(entry, placeholder)
    entry:SetSkin(ui.skinName)
    entry:SetFont("marauth.builder.editor.body")
    entry:SetPaintBackground(true)
    entry:SetPlaceholderText(placeholder or "")

    return entry
end

function ui.Caption(parent, text)
    local label = parent:Add("DLabel")
    label:Dock(TOP)
    label:SetFont("marauth.builder.editor.caption")
    label:SetDark(true)
    label:SetText(text or "")
    label:SetTall(ScreenScale(7))

    return label
end

function ui.Body(parent, text, color)
    local label = parent:Add("DLabel")
    label:Dock(TOP)
    label:SetFont("marauth.builder.editor.body")
    label:SetDark(true)

    if ( color ) then
        label:SetTextColor(color)
    end

    label:SetWrap(true)
    label:SetAutoStretchVertical(true)
    label:SetText(text or "")

    return label
end

function ui.Field(parent, caption, placeholder)
    ui.Caption(parent, caption)
    local entry = parent:Add("DTextEntry")
    entry:Dock(TOP)
    entry:SetTall(ScreenScale(11))
    entry:DockMargin(0, ScreenScale(1), 0, ScreenScale(3))

    return ui.StyleEntry(entry, placeholder)
end

function ui.StyleChoice(choice)
    choice:SetSkin(ui.skinName)
    choice:SetFont("marauth.builder.editor.body")
    choice:SetSortItems(false)

    return choice
end

--- Styles a scroll panel's bar as a slim Hammer list bar.
---@param scroll Panel
---@return Panel
function ui.StyleScroll(scroll)
    scroll:SetSkin(ui.skinName)
    scroll:SetPadding(0)
    local bar = scroll:GetVBar()
    bar:SetHideButtons(true)
    bar:SetWide(ScreenScale(3.5))

    return scroll
end

--- Remembers what the cursor rests on so the workspace can draw its tooltip and status hint.
---@param panel Panel
---@param title? string
---@param shortcut? string
---@param hint? string
function ui.SetHover(panel, title, shortcut, hint)
    ui.hover = { panel = panel, title = title, shortcut = shortcut, startedAt = RealTime() }

    if ( hint and IsValid(EDITOR.frame) ) then
        EDITOR.frame.statusbar:SetHint(hint)
    end
end

--- Forgets the hovered control if it still owns the tooltip.
---@param panel Panel
function ui.ClearHover(panel)
    if ( ui.hover and ui.hover.panel == panel ) then
        ui.hover = nil
    end

    if ( IsValid(EDITOR.frame) ) then
        EDITOR.frame.statusbar:SetHint(nil)
    end
end

--- Paints the shared tooltip above the workspace once the cursor has settled on a control.
---@param width number
---@param height number
function ui.PaintTooltip(width, height)
    local hover = ui.hover

    if ( !hover or !hover.title or !IsValid(hover.panel) or !hover.panel:IsVisible() or RealTime() - hover.startedAt < TOOLTIP_DELAY ) then
        return
    end

    local alpha = ui.EaseOut(ui.Progress(hover.startedAt + TOOLTIP_DELAY, TOOLTIP_FADE))
    local title = marauth.language:Translate(hover.title)
    surface.SetFont("marauth.builder.editor.caption")
    local titleWide, titleTall = surface.GetTextSize(title)
    local keyWide = 0

    if ( hover.shortcut ) then
        surface.SetFont("marauth.builder.editor.key")
        keyWide = surface.GetTextSize(hover.shortcut) + ScreenScale(5)
    end

    local pad = ScreenScale(2)
    local wide = titleWide + keyWide + pad * 2
    local tall = titleTall + pad
    local panelX, panelY = hover.panel:LocalToScreen(0, 0)
    local x = math.Clamp(panelX, 2, width - wide - 2)
    local y = panelY + hover.panel:GetTall() + ScreenScale(1)

    if ( y + tall > height ) then
        y = panelY - tall - ScreenScale(1)
    end

    surface.SetAlphaMultiplier(alpha)
    ui.Rect(x + 2, y + 2, wide, tall, ui.colors.shadow)
    ui.Rect(x, y, wide, tall, ui.colors.tooltip)
    marauth.render().Rect(x, y, wide, tall):Outline(1):Color(ui.colors.line.r, ui.colors.line.g, ui.colors.line.b, 255):Draw()
    draw.SimpleText(title, "marauth.builder.editor.caption", x + pad, y + tall / 2, ui.colors.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( hover.shortcut ) then
        draw.SimpleText(hover.shortcut, "marauth.builder.editor.key", x + wide - pad, y + tall / 2, ui.colors.accent, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    surface.SetAlphaMultiplier(1)
end

local BUTTON = {}

AccessorFunc(BUTTON, "bLocked", "Locked", FORCE_BOOL)
AccessorFunc(BUTTON, "bSelected", "Selected", FORCE_BOOL)

function BUTTON:Init()
    self:SetSkin(ui.skinName)
    self:SetFont("marauth.builder.editor.action")
    self:SetText("")
    self:SetTall(ScreenScale(10))
    self:SetCursor("hand")
end

function BUTTON:SetAction(label)
    self.label = marauth.language:Translate(tostring(label or ""))
    self:SetText(self.label)
    surface.SetFont("marauth.builder.editor.action")
    local inset = self.glyph and ScreenScale(7) or 0
    self:SetWide(surface.GetTextSize(self.label) + ScreenScale(9) + inset)
end

--- Places a glyph before the button's label.
---@param glyph? string
function BUTTON:SetGlyph(glyph)
    self.glyph = glyph
    self:SetContentAlignment(glyph and 4 or 5)
    self:SetTextInset(glyph and ScreenScale(9) or 0, 0)

    if ( self.label ) then
        self:SetAction(self.label)
    end
end

function BUTTON:SetCallback(callback)
    self.callback = callback
end

function BUTTON:DoClick()
    if ( !self:GetLocked() and isfunction(self.callback) ) then
        self.callback()
    end
end

function BUTTON:SetLocked(bLocked)
    self.bLocked = bLocked == true
    self:SetEnabled(!self.bLocked)
end

function BUTTON:SetSelected(bSelected)
    if ( self.bSelected == (bSelected == true) ) then
        return
    end

    self.bSelected = bSelected == true
    self.m_bSelected = self.bSelected
    self:SetToggle(self.bSelected)
    self:InvalidateLayout()
end

function BUTTON:PaintOver(_, h)
    if ( self.glyph ) then
        ui.DrawGlyph(self.glyph, ScreenScale(5), h / 2, h * 0.62, self:IsEnabled() and (self.glyphColor or ui.colors.text) or ui.colors.disabled)
    end
end

--- Retains compatibility with button painters surviving a partial control refresh.
---@return number
function BUTTON:UpdateHoverFrac()
    self.hoverFraction = ui.Damp(self.hoverFraction or 0, self:IsHovered() and 1 or 0, 14)
    return self.hoverFraction
end

function BUTTON:OnCursorEntered()
    self:InvalidateLayout(true)

    if ( self.editorHint ) then
        ui.SetHover(self, nil, nil, self.editorHint)
    end
end

function BUTTON:OnCursorExited()
    self:InvalidateLayout(true)

    if ( self.editorHint ) then
        ui.ClearHover(self)
    end
end

vgui.Register("marauth.builder.editor.action", BUTTON, "DButton")

--- Creates a text button bound to a callback.
---@param parent Panel
---@param label string
---@param callback function
---@param glyph? string
---@return Panel
function ui.Action(parent, label, callback, glyph)
    local button = parent:Add("marauth.builder.editor.action")
    button:SetGlyph(glyph)
    button:SetAction(label)
    button:SetCallback(callback)

    return button
end

local TOOL = {}

function TOOL:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetCursor("hand")
    self.hoverFraction = 0
    self.bChecked = false
    self.bEnabled = true
end

--- Binds this button to a registered editor command, which supplies its glyph, tooltip, state and action.
---@param id string
function TOOL:SetCommand(id)
    self.command = EDITOR:GetCommand(id)
    self.glyph = self.command.glyph
end

--- Reflects the bound command's state, using the workspace's per-frame context.
---@param context table
function TOOL:Refresh(context)
    local command = self.command

    if ( !command ) then
        return
    end

    self.bEnabled = !command.IsEnabled or command.IsEnabled(context) == true
    self.bChecked = command.IsChecked != nil and command.IsChecked(context) == true
end

function TOOL:DoClick()
    if ( !self.bEnabled ) then
        return
    end

    if ( self.command ) then
        EDITOR:RunCommand(self.command.id)
    elseif ( isfunction(self.callback) ) then
        self.callback()
    end
end

function TOOL:OnCursorEntered()
    local command = self.command

    if ( command ) then
        ui.SetHover(self, command.label, command.shortcut, command.hint or command.label)
    elseif ( self.tooltip ) then
        ui.SetHover(self, self.tooltip)
    end
end

function TOOL:OnCursorExited()
    ui.ClearHover(self)
end

local toolFace = {}

function TOOL:Paint(w, h)
    self.hoverFraction = ui.Damp(self.hoverFraction, self.Hovered and self.bEnabled and 1 or 0, 18)
    local hover = self.hoverFraction
    local offset = 0

    if ( self.bChecked and !self.bFloatingCheck ) then
        ui.Sunken(0, 0, w, h, ui.colors.selected)
        offset = 1
    elseif ( self.Depressed and self.bEnabled ) then
        ui.Sunken(0, 0, w, h, ui.colors.faceDown)
        offset = 1
    elseif ( hover > 0.02 ) then
        surface.SetAlphaMultiplier(hover)
        ui.Raised(0, 0, w, h, ui.Mix(ui.colors.face, ui.colors.faceHover, hover, toolFace))
        surface.SetAlphaMultiplier(1)
    end

    local color = self.bEnabled and ui.colors.text or ui.colors.disabled

    if ( self.bChecked ) then
        color = MARAUTH_COLOR_WHITE
    end

    ui.DrawGlyph(self.glyph or "help", w / 2 + offset, h / 2 + offset, math.floor(math.min(w, h) * 0.66), color)

    return true
end

vgui.Register("marauth.builder.editor.tool", TOOL, "DButton")

local TAB = {}

function TAB:Init()
    self:SetSkin(ui.skinName)
    self:SetText("")
    self:SetCursor("hand")
    self.hoverFraction = 0
end

function TAB:Paint(w, h)
    local bActive = self:GetParent().active == self.id
    self.hoverFraction = ui.Damp(self.hoverFraction, (self.Hovered or bActive) and 1 or 0, 16)
    local color = bActive and ui.colors.text or (self.Hovered and ui.colors.text or ui.colors.muted)
    surface.SetFont("marauth.builder.editor.caption")
    local textWide = surface.GetTextSize(self.label)
    local glyphSize = math.floor(h * 0.56)
    local gap = ScreenScale(1)
    local x = math.floor((w - textWide - glyphSize - gap) / 2)
    ui.DrawGlyph(self.glyph, x + glyphSize / 2, h / 2, glyphSize, color)
    draw.SimpleText(self.label, "marauth.builder.editor.caption", x + glyphSize + gap, h / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    return true
end

vgui.Register("marauth.builder.editor.tab", TAB, "DButton")

local TABS = {}

function TABS:Init()
    self.buttons = {}
    self.ordered = {}
    self.indicatorX = 0
    self.indicatorWide = 0
    self:SetTall(ScreenScale(10))
end

--- Adds a page to the strip.
---@param id string
---@param label string
---@param glyph string
---@param callback function
---@return Panel
function TABS:AddTab(id, label, glyph, callback)
    local button = self:Add("marauth.builder.editor.tab")
    button.id = id
    button.label = label
    button.glyph = glyph

    button.DoClick = function()
        callback()
    end

    self.buttons[id] = button
    self.ordered[#self.ordered + 1] = button
    self:InvalidateLayout()

    return button
end

--- Moves the raised page marker to one tab.
---@param id string
function TABS:SetActive(id)
    self.active = id
end

function TABS:PerformLayout(w, h)
    local count = #self.ordered

    if ( count == 0 or w <= 0 ) then
        return
    end

    local wide = math.floor(w / count)

    for index, button in ipairs(self.ordered) do
        button:SetPos((index - 1) * wide, 0)
        button:SetSize(index == count and w - (count - 1) * wide or wide, h)
    end
end

function TABS:Paint(w, h)
    ui.Rect(0, 0, w, h, ui.colors.faceDown)
    local active = self.buttons[self.active]

    if ( IsValid(active) ) then
        local x, wide = active:GetX(), active:GetWide()

        if ( self.indicatorWide == 0 ) then
            self.indicatorX, self.indicatorWide = x, wide
        end

        self.indicatorX = ui.Damp(self.indicatorX, x, 20)
        self.indicatorWide = ui.Damp(self.indicatorWide, wide, 20)
        local left = math.floor(self.indicatorX)
        local stripe = math.max(2, ScreenScale(0.5))
        ui.Rect(left, 0, math.floor(self.indicatorWide), h, ui.colors.dock)
        ui.Rect(left, 0, math.floor(self.indicatorWide), stripe, ui.colors.accent)
    end

    ui.Rect(0, h - 1, w, 1, ui.colors.bevelDark)
end

vgui.Register("marauth.builder.editor.tabs", TABS, "EditablePanel")

local SPLITTER = {}

function SPLITTER:Init()
    self:SetMouseInputEnabled(true)
    self:SetCursor("sizewe")
    self.hoverFraction = 0
end

--- Reports drags to `owner:OnSplit(kind, x, y)` in the owner's own coordinates.
---@param kind string `vertical` drags sideways and `horizontal` drags up and down.
---@param owner Panel
function SPLITTER:SetSplitKind(kind, owner)
    self.kind = kind
    self.owner = owner
    self:SetCursor(kind == "horizontal" and "sizens" or "sizewe")
end

function SPLITTER:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then
        return
    end

    self.bDragging = true
    self:MouseCapture(true)
end

function SPLITTER:OnMouseReleased()
    self.bDragging = false
    self:MouseCapture(false)
end

function SPLITTER:Think()
    if ( !self.bDragging or !IsValid(self.owner) ) then
        return
    end

    local x, y = self.owner:CursorPos()
    self.owner:OnSplit(self.kind, x, y)
end

function SPLITTER:Paint(w, h)
    self.hoverFraction = ui.Damp(self.hoverFraction, (self.Hovered or self.bDragging) and 1 or 0, 18)
    ui.Rect(0, 0, w, h, ui.colors.dock)

    if ( self.hoverFraction > 0.02 ) then
        surface.SetAlphaMultiplier(self.hoverFraction)
        ui.Rect(0, 0, w, h, ui.colors.accent)
        surface.SetAlphaMultiplier(1)
    end

    return true
end

vgui.Register("marauth.builder.editor.splitter", SPLITTER, "DPanel")

local OPTION = {}

function OPTION:Init()
    self:SetSkin(ui.skinName)
    self:SetFont("marauth.builder.editor.menu")
    self:SetCursor("arrow")
end

--- Declares what the option shows beside its label.
---@param glyph? string
---@param shortcut? string
function OPTION:SetDetails(glyph, shortcut)
    self.glyph = glyph
    self.shortcut = shortcut
end

function OPTION:AddSubMenu()
    local submenu = vgui.Create("marauth.builder.editor.menu", self)
    submenu:SetVisible(false)
    submenu:SetParent(self)
    self:SetSubMenu(submenu)

    return submenu
end

function OPTION:PerformLayout()
    surface.SetFont("marauth.builder.editor.menu")
    local wide = ScreenScale(11) + surface.GetTextSize(self:GetText()) + ScreenScale(8)

    if ( self.shortcut ) then
        wide = wide + surface.GetTextSize(self.shortcut) + ScreenScale(8)
    end

    local tall = ScreenScale(9)
    self:SetSize(math.max(self:GetParent():GetWide(), wide), tall)

    if ( IsValid(self.SubMenuArrow) ) then
        local size = math.floor(tall * 0.6)
        self.SubMenuArrow:SetSize(size, size)
        self.SubMenuArrow:SetPos(self:GetWide() - size - ScreenScale(1), (tall - size) / 2)
    end
end

function OPTION:Paint(w, h)
    local bEnabled = self:IsEnabled()
    local color = bEnabled and ui.colors.text or ui.colors.disabled
    local column = ScreenScale(10)

    if ( self:GetChecked() ) then
        ui.DrawGlyph("apply", column / 2, h / 2, math.floor(h * 0.62), bEnabled and ui.colors.accent or ui.colors.disabled)
    elseif ( self.glyph ) then
        ui.DrawGlyph(self.glyph, column / 2, h / 2, math.floor(h * 0.62), bEnabled and ui.colors.muted or ui.colors.disabled)
    end

    draw.SimpleText(self:GetText(), "marauth.builder.editor.menu", column, h / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( self.shortcut ) then
        draw.SimpleText(self.shortcut, "marauth.builder.editor.key", w - ScreenScale(3), h / 2, ui.colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    return true
end

vgui.Register("marauth.builder.editor.menu_option", OPTION, "DMenuOption")

DEFINE_BASECLASS("DMenu")

local MENU = {}

function MENU:Init()
    self:SetSkin(ui.skinName)
    self:SetMinimumWidth(ScreenScale(60))
    self.highlightY = 0
    self.highlightTall = 0
    self.highlightAlpha = 0
end

function MENU:AddOption(text, callback)
    local option = vgui.Create("marauth.builder.editor.menu_option", self)
    option:SetMenu(self)
    option:SetText(marauth.language:Translate(text))

    if ( callback ) then
        option.DoClick = callback
    end

    self:AddPanel(option)

    return option
end

function MENU:AddSubMenu(text, callback)
    local option = vgui.Create("marauth.builder.editor.menu_option", self)
    local submenu = option:AddSubMenu()
    option:SetMenu(self)
    option:SetText(marauth.language:Translate(text))

    if ( callback ) then
        option.DoClick = callback
    end

    self:AddPanel(option)

    return submenu, option
end

function MENU:AddSpacer()
    local spacer = BaseClass.AddSpacer(self)
    spacer:SetTall(ScreenScale(2.5))

    return spacer
end

--- Adds an option that runs a registered editor command and shows its glyph, shortcut and current state.
---@param id string
---@return Panel
function MENU:AddCommand(id)
    local command = EDITOR:GetCommand(id)
    local option = self:AddOption(marauth.language:Translate(command.label), function()
        EDITOR:RunCommand(id)
    end)

    local context = EDITOR:GetCommandContext()
    option:SetDetails(command.glyph, command.shortcut)
    option:SetEnabled(!command.IsEnabled or command.IsEnabled(context) == true)
    option:SetChecked(command.IsChecked != nil and command.IsChecked(context) == true)

    return option
end

function MENU:Open(x, y, bSkipAnimation, owner)
    BaseClass.Open(self, x, y, bSkipAnimation, owner)

    if ( ui.HasMotion() ) then
        self.openedAt = RealTime()
        self.restX, self.restY = self:GetPos()
        self:SetAlpha(0)
    end
end

function MENU:Hide()
    BaseClass.Hide(self)
    self.highlightAlpha = 0
end

--- Finds the option the highlight should sit on, which stays on a parent while its submenu is open.
---@return Panel|nil
function MENU:GetHighlightedOption()
    local openSubMenu = self:GetOpenSubMenu()

    for _, option in ipairs(self:GetCanvas():GetChildren()) do
        if ( option.SubMenu and option.SubMenu == openSubMenu or option.Hovered and option.IsEnabled and option:IsEnabled() ) then
            return option
        end
    end
end

function MENU:Think()
    if ( self.openedAt ) then
        local fraction = ui.EaseOut(ui.Progress(self.openedAt, MENU_OPEN_TIME))
        self:SetAlpha(255 * fraction)
        self:SetPos(self.restX, self.restY - (1 - fraction) * ScreenScale(1.5))

        if ( fraction >= 1 ) then
            self.openedAt = nil
        end
    end

    local option = self:GetHighlightedOption()

    if ( IsValid(option) ) then
        local y = option:GetY() + self:GetCanvas():GetY()

        if ( self.highlightAlpha < 0.05 ) then
            self.highlightY = y
        end

        self.highlightY = ui.Damp(self.highlightY, y, 34)
        self.highlightTall = option:GetTall()
    end

    self.highlightAlpha = ui.Damp(self.highlightAlpha, IsValid(option) and 1 or 0, 26)
end

function MENU:Paint(w, h)
    ui.Rect(2, 2, w, h, ui.colors.shadow)
    ui.Raised(0, 0, w, h, ui.colors.face)

    if ( self.highlightAlpha > 0.02 ) then
        surface.SetAlphaMultiplier(self.highlightAlpha)
        ui.Rect(2, math.floor(self.highlightY), w - 4, self.highlightTall, ui.colors.selected)
        surface.SetAlphaMultiplier(1)
    end

    return true
end

vgui.Register("marauth.builder.editor.menu", MENU, "DMenu")

--- Starts a new editor menu, closing any that is already open.
---@return Panel
function ui.Menu()
    CloseDermaMenus()
    return vgui.Create("marauth.builder.editor.menu")
end

DEFINE_BASECLASS("DFrame")

local DIALOG = {}

function DIALOG:Init()
    self:SetSkin(ui.skinName)
    self:ShowCloseButton(true)
    self:SetDraggable(true)
    self:SetSizable(false)
    self:SetDeleteOnClose(true)
    self:DockPadding(ScreenScale(5), 29, ScreenScale(5), ScreenScale(5))
    self.lblTitle:SetFont("marauth.builder.editor.caption")
    self.btnMinim:SetVisible(false)
    self.btnMaxim:SetVisible(false)
    self:SetAlpha(ui.HasMotion() and 0 or 255)
    self.openedAt = RealTime()
end

function DIALOG:Think()
    if ( self.openedAt ) then
        local fraction = ui.EaseOut(ui.Progress(self.openedAt, DIALOG_OPEN_TIME))
        self:SetAlpha(255 * fraction)

        if ( fraction >= 1 ) then
            self.openedAt = nil
        end
    end

    BaseClass.Think(self)
end

function DIALOG:Paint(w, h)
    DisableClipping(true)
    local left, top = self:ScreenToLocal(0, 0)
    ui.Rect(left, top, ScrW(), ScrH(), ui.colors.shadow)
    ui.Rect(4, 4, w, h, ui.colors.shadow)
    DisableClipping(false)
    ui.Raised(0, 0, w, h, ui.colors.face)
    ui.Rect(2, 2, w - 4, 22, ui.colors.selected)

    return true
end

vgui.Register("marauth.builder.editor.dialog", DIALOG, "DFrame")

function ui.Modal(title, wide, tall)
    local dialog = vgui.Create("marauth.builder.editor.dialog")

    if ( IsValid(EDITOR.frame) ) then
        dialog:SetParent(EDITOR.frame)
    end

    dialog:SetTitle(title)
    dialog:SetSize(wide, tall)
    dialog:Center()
    dialog:MakePopup()

    return dialog
end

function ui.Confirm(title, text, label, _, callback)
    local dialog = ui.Modal(title, ScreenScale(150), ScreenScale(75))
    ui.Body(dialog, text)
    local actions = dialog:Add("EditablePanel")
    actions:Dock(BOTTOM)
    actions:SetTall(ScreenScale(12))

    local confirm = ui.Action(actions, label, function()
        dialog:Close()
        callback()
    end, "apply")

    confirm:Dock(RIGHT)

    local cancel = ui.Action(actions, marauth.language:Get("builder.panel.action.cancel"), function()
        dialog:Close()
    end)

    cancel:Dock(LEFT)

    return dialog
end

function ui.RelativeTime(value)
    return BUILDER.creativeUI.RelativeTime(value)
end
