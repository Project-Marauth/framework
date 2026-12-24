--- Open cinematic controls shared by the Build Mode and zone workspaces.
---@realm client

local BUILDER = marauth.builder
BUILDER.creativeUI = BUILDER.creativeUI or {}

local ui = BUILDER.creativeUI
local kit = marauth.kit
local ENTRY_SHADOW_MATRIX = Matrix()
ENTRY_SHADOW_MATRIX:SetTranslation(Vector(1, 1, 0))

--- Keeps open menu typography readable with two restrained offset shadows.
---@param text string
---@param font string
---@param x number
---@param y number
---@param color Color
---@param alignX? number
---@param alignY? number
function ui.DrawTextShadow(text, font, x, y, color, alignX, alignY)
    local alpha = color.a or 255
    draw.SimpleText(text, font, x + 2, y + 2, ColorAlpha(MARAUTH_COLOR_BLACK, alpha * 0.4), alignX, alignY)
    draw.SimpleText(text, font, x + 1, y + 1, ColorAlpha(MARAUTH_COLOR_BLACK, alpha * 0.85), alignX, alignY)

    return draw.SimpleText(text, font, x, y, color, alignX, alignY)
end

--- Shadows native entry glyphs without replacing caret, selection or horizontal scrolling.
---@param entry Panel
---@param textColor Color
---@param highlightColor Color
---@param cursorColor Color
function ui.DrawEntryText(entry, textColor, highlightColor, cursorColor)
    cam.PushModelMatrix(ENTRY_SHADOW_MATRIX, true)
    local bDrawn, reason = pcall(entry.DrawTextEntryText, entry, MARAUTH_COLOR_BLACK_80, ColorAlpha(MARAUTH_COLOR_BLACK, 0), ColorAlpha(MARAUTH_COLOR_BLACK, 0))
    cam.PopModelMatrix()

    if ( !bDrawn ) then
        marauth.util:PrintError("[Build Mode UI] Could not draw entry shadow: " .. tostring(reason))
        return
    end

    entry:DrawTextEntryText(textColor, highlightColor, cursorColor)
end

--- Applies the framework's letterspacing to static ASCII labels.
---@param text string
---@return string
function ui.Spaced(text)
    return marauth.typography.LetterSpace(text)
end

--- Returns a label's rendered width including its horizontal breathing room.
function ui.LabelWidth(text, font, padding)
    surface.SetFont(font)
    return surface.GetTextSize(text) + (padding or ScreenScale(8))
end

--- Draws an understated rule without enclosing its parent.
function ui.HairlineBottom(w, h, color)
    marauth.render.Draw(0, 0, h - 1, w, 1, color or MARAUTH_COLOR_WHITE_10)
end

local ACTION = {}

AccessorFunc(ACTION, "bLocked", "Locked", FORCE_BOOL)

function ACTION:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
    self:SetTall(ScreenScale(12))
end

--- Sets an open, letterspaced monochrome action label.
function ACTION:SetAction(text)
    self.spacedLabel = ui.Spaced(text)
    self:SetWide(ui.LabelWidth(self.spacedLabel, "marauth.builder.action"))
end

function ACTION:SetCallback(callback)
    self.callback = callback
end

function ACTION:DoClick()
    if ( self:GetLocked() or !isfunction(self.callback) ) then
        return
    end

    self.callback()
end

function ACTION:Paint(w, h)
    if ( !self.spacedLabel ) then
        return
    end

    local fraction = self:UpdateHoverFrac()
    local bSelected = self:GetSelected()
    local alpha = self:GetLocked() and 55 or Lerp(fraction, 145, 255)
    local width = bSelected and w - ScreenScale(4) or (w - ScreenScale(4)) * fraction

    ui.DrawTextShadow(self.spacedLabel, "marauth.builder.action", w / 2, h / 2 - fraction, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if ( width > 0 ) then
        marauth.render.Draw(0, ScreenScale(2), h - ScreenScale(1), width, 1, ColorAlpha(MARAUTH_COLOR_WHITE, bSelected and 220 or fraction * 120))
    end
end

function ACTION:PaintOver()
end

vgui.Register("marauth.builder.action", ACTION, "marauth.button.base")

local WINDOW = {}

function WINDOW:Init()
    self:SetTitle("")
    self:ShowCloseButton(false)
    self:SetDraggable(false)
    self:SetSizable(false)
    self:SetDeleteOnClose(true)
    self:SetPaintShadow(false)
    self:SetBackgroundBlur(false)
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)

    if ( IsValid(self.btnMinim) ) then
        self.btnMinim:SetVisible(false)
    end

    if ( IsValid(self.btnMaxim) ) then
        self.btnMaxim:SetVisible(false)
    end

    self.closeButton = self:Add("marauth.builder.action")
    self.closeButton:SetAction(marauth.language:Get("builder.panel.action.close"))

    self.closeButton:SetCallback(function()
        self:Close()
    end)

    self.closeButton:SetZPos(100)
    self:MakePopup()
    self:SetAlpha(0)
    self:AlphaTo(255, 0.2)
end

--- Sizes the content region inside a cinematic full-screen wash.
function WINDOW:SetCreativeRegion(title, wide, tall)
    self.heading = ui.Spaced(title)
    self.regionWide = math.min(wide, ScrW() * 0.88)
    self.regionTall = math.min(tall, ScrH() * 0.86)
    self:InvalidateLayout()
end

function WINDOW:PerformLayout(w, h)
    if ( !self.regionWide ) then
        return
    end

    self.regionX = (w - self.regionWide) / 2
    self.regionY = (h - self.regionTall) / 2
    self:DockPadding(self.regionX, self.regionY + ScreenScale(25), self.regionX, self.regionY)
    self.closeButton:SetPos(self.regionX + self.regionWide - self.closeButton:GetWide(), self.regionY + ScreenScale(5))
end

function WINDOW:OnKeyCodePressed(key)
    if ( key == KEY_ESCAPE ) then
        self:Close()
    end
end

function WINDOW:Paint(w, h)
    marauth.render.DrawMaterial(0, 0, 0, w, h, MARAUTH_COLOR_BLACK_80, marauth.ui.backdrops.cinematic)

    if ( !self.regionX ) then
        return
    end

    ui.DrawTextShadow("01", "marauth.builder.ghost", self.regionX - ScreenScale(6), self.regionY + ScreenScale(10), MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    ui.DrawTextShadow(self.heading or "", "marauth.builder.title", self.regionX, self.regionY + ScreenScale(10), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    marauth.render.Draw(0, self.regionX, self.regionY + ScreenScale(20), self.regionWide * 0.7, 1, MARAUTH_COLOR_WHITE_20)
end

vgui.Register("marauth.builder.window", WINDOW, "DFrame")

--- Creates a frame-free cinematic workspace with an independent content region.
function ui.Modal(title, wide, tall)
    local window = vgui.Create("marauth.builder.window")
    window:SetCreativeRegion(title, wide, tall)

    return window
end

local BODY = {}

function BODY:Init()
    self.text = ""
    self.font = "marauth.builder.body"
    self.textColor = MARAUTH_COLOR_WHITE_70
    self.lines = {}
    self:SetMouseInputEnabled(false)
end

function BODY:SetText(text)
    self.text = tostring(text or "")
    self:InvalidateLayout()
end

function BODY:GetText()
    return self.text
end

function BODY:SetTextColor(color)
    self.textColor = color
end

function BODY:SetFont(font)
    self.font = font
    self:InvalidateLayout()
end

--- Measures wrapped copy after docking gives the label its actual available width.
function BODY:PerformLayout(w)
    self.lines = {}

    for _, paragraph in ipairs(string.Explode("\n", self.text)) do
        local wrapped = kit.WrapText(paragraph, self.font, math.max(1, w))

        for _, line in ipairs(wrapped) do
            self.lines[#self.lines + 1] = line
        end
    end

    surface.SetFont(self.font)
    local _, lineHeight = surface.GetTextSize("A")
    self.lineHeight = lineHeight + ScreenScale(1)
    local height = math.max(self.lineHeight, #self.lines * self.lineHeight)

    if ( self:GetTall() != height ) then
        self:SetTall(height)
        self:InvalidateParent()
    end
end

function BODY:Paint()
    for index, line in ipairs(self.lines) do
        ui.DrawTextShadow(line, self.font, 0, (index - 1) * (self.lineHeight or 0), self.textColor)
    end
end

vgui.Register("marauth.builder.body_text", BODY, "EditablePanel")

--- Docks readable copy with wrapping constrained to its laid-out content region.
function ui.Body(parent, text, color)
    local label = parent:Add("marauth.builder.body_text")
    label:Dock(TOP)
    label:SetFont("marauth.builder.body")
    label:SetTextColor(color or MARAUTH_COLOR_WHITE_70)
    label:SetText(text)

    return label
end

--- Docks a numbered letterspaced heading with a short open rule.
function ui.Section(parent, index, title)
    local section = parent:Add("EditablePanel")
    section:Dock(TOP)
    section:DockMargin(0, ScreenScale(index > 1 and 8 or 2), 0, ScreenScale(3))
    section:SetTall(ScreenScale(16))
    section.spacedTitle = ui.Spaced(title)
    section.indexLabel = string.format("%02d", index)
    section.titleOffset = math.max(ScreenScale(28), ui.LabelWidth(section.indexLabel, "marauth.builder.ghost", ScreenScale(6)))
    marauth.typography.SetRevealIndex(section, index - 1)

    section.Paint = function(this, w, h)
        local reveal = marauth.typography.GetRevealFrac(this)
        ui.DrawTextShadow(this.indexLabel, "marauth.builder.ghost", this.titleOffset - ScreenScale(6), h / 2, ColorAlpha(MARAUTH_COLOR_WHITE, reveal * 40), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        ui.DrawTextShadow(this.spacedTitle, "marauth.builder.action", this.titleOffset, h / 2, ColorAlpha(MARAUTH_COLOR_WHITE, reveal * 220), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        marauth.render.Draw(0, this.titleOffset, h - ScreenScale(2), math.max(0, w - this.titleOffset) * 0.35 * reveal, 1, MARAUTH_COLOR_WHITE_10)
    end

    return section
end

--- Styles an entry with an underline and no surrounding field box.
function ui.StyleEntry(entry, placeholder)
    entry:SetFont("marauth.builder.body")
    entry:SetTextColor(MARAUTH_COLOR_WHITE)
    entry:SetCursorColor(MARAUTH_COLOR_WHITE)
    entry:SetPaintBackground(false)
    entry:SetPlaceholderText(placeholder or "")

    entry.Paint = function(this, w, h)
        ui.DrawEntryText(this, MARAUTH_COLOR_WHITE, MARAUTH_COLOR_WHITE_40, MARAUTH_COLOR_WHITE)

        if ( this:GetText() == "" ) then
            ui.DrawTextShadow(this:GetPlaceholderText() or "", "marauth.builder.body", 0, h / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        ui.HairlineBottom(w, h, this:HasFocus() and MARAUTH_COLOR_WHITE_70 or MARAUTH_COLOR_WHITE_20)
    end

    return entry
end

function ui.Caption(parent, text)
    local label = parent:Add("DLabel")
    label:Dock(TOP)
    label:SetFont("marauth.builder.caption")
    label:SetExpensiveShadow(1, MARAUTH_COLOR_BLACK_80)
    label:SetTextColor(MARAUTH_COLOR_WHITE_40)
    label:SetText(ui.Spaced(text))
    label:SizeToContentsY()

    return label
end

function ui.Field(parent, caption, placeholder, hint)
    ui.Caption(parent, caption)
    local entry = parent:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, ScreenScale(1), 0, ScreenScale(5))
    entry:SetTall(ScreenScale(12))
    ui.StyleEntry(entry, placeholder)

    if ( hint ) then
        entry:SetTooltip(hint)
    end

    return entry
end

--- Builds open text tabs, keeping selected and hover states monochrome.
function ui.ChoiceRow(parent, entries, options)
    local row = parent:Add("DIconLayout")
    row:Dock(TOP)
    row:SetTall(ScreenScale(13))
    row:SetSpaceX(ScreenScale(4))
    row:SetSpaceY(ScreenScale(2))

    for _, entry in ipairs(entries) do
        local button = row:Add("marauth.builder.action")
        button:SetTall(options.tall or ScreenScale(13))
        button:SetAction(marauth.language:Translate(entry.name))

        button:SetCallback(function()
            options.setSelected(entry.id)
        end)

        button.Think = function(this)
            this:SetSelected(options.getSelected() == entry.id)
        end

        if ( entry.description ) then
            button:SetTooltip(marauth.language:Translate(entry.description))
        end
    end

    return row
end

--- Confirms an authored change in the same open cinematic presentation.
function ui.Confirm(title, body, label, _, callback)
    local wide = ScreenScale(190)
    local lines = kit.WrapText(body, "marauth.builder.body", wide)
    surface.SetFont("marauth.builder.body")
    local _, lineHeight = surface.GetTextSize("A")
    local window = ui.Modal(title, wide, ScreenScale(55) + #lines * lineHeight)
    ui.Body(window, body)

    local actions = window:Add("EditablePanel")
    actions:Dock(BOTTOM)
    actions:SetTall(ScreenScale(15))

    local cancel = actions:Add("marauth.builder.action")
    cancel:Dock(LEFT)
    cancel:SetAction(marauth.language:Get("builder.panel.action.cancel"))

    cancel:SetCallback(function()
        window:Close()
    end)

    local confirm = actions:Add("marauth.builder.action")
    confirm:Dock(RIGHT)
    confirm:SetAction(label)

    confirm:SetCallback(function()
        window:Close()
        callback()
    end)

    return window
end

function ui.RelativeTime(time)
    return kit.RelativeTime(time)
end

--- Keeps creative context menus open and monochrome over the world.
function ui.StyleMenu(menu)
    if ( menu.bCreativeStyled ) then
        return menu
    end

    menu.bCreativeStyled = true

    menu.Paint = function()
    end

    local AddOption = menu.AddOption
    local AddSubMenu = menu.AddSubMenu

    menu.AddOption = function(this, text, callback)
        local option = AddOption(this, text, callback)
        ui.StyleMenuOption(option, text)

        return option
    end

    menu.AddSubMenu = function(this, text)
        local submenu, option = AddSubMenu(this, text)
        ui.StyleMenu(submenu)
        ui.StyleMenuOption(option, text)

        return submenu, option
    end

    return menu
end

--- Replaces a menu item's box with a readable label and travelling underline.
function ui.StyleMenuOption(option, text)
    text = marauth.language:Translate(text)
    option:SetFont("marauth.builder.body")
    option:SetTextColor(MARAUTH_COLOR_WHITE)
    option:SetText("")
    option.creativeText = text
    option:SetWide(ui.LabelWidth(text, "marauth.builder.body", ScreenScale(8)))

    option.PerformLayout = function(this)
        this:SetSize(math.max(this:GetParent():GetWide(), ui.LabelWidth(this.creativeText, "marauth.builder.body", ScreenScale(8))), ScreenScale(13))

        if ( IsValid(this.SubMenuArrow) ) then
            this.SubMenuArrow:SetSize(ScreenScale(4), ScreenScale(6))
            this.SubMenuArrow:CenterVertical()
            this.SubMenuArrow:AlignRight(ScreenScale(1))
        end
    end

    if ( IsValid(option.SubMenuArrow) ) then
        option.SubMenuArrow.Paint = function(_, w, h)
            ui.DrawTextShadow(">", "marauth.builder.body", w / 2, h / 2, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    option.Paint = function(this, w, h)
        local bHovered = this:IsHovered()
        ui.DrawTextShadow(this.creativeText, "marauth.builder.body", ScreenScale(3), h / 2, bHovered and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if ( bHovered ) then
            marauth.render.Draw(0, ScreenScale(3), h - 1, w - ScreenScale(6), 1, MARAUTH_COLOR_WHITE_70)
        end
    end
end
