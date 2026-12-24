--- The kit's controls: section header, text, actions, chips, inline actions, list rows, tags, toggles, progress rails, detail lines, the back link, and the controls a setting is changed with: sliders, key buttons, segmented strips and dropdowns. Each one eases its hover through `marauth.kit.Hover` and joins its parent's reveal cascade, so a page built from them moves as one piece.
---@realm client

local kit = marauth.kit

---@class marauth.kit.section : Panel
--- Section header: optional ghost numeral, letterspaced title, a rule that fades out to the right, and optional trailing meta text.
local SECTION = {}

function SECTION:Init()
    self:SetTall(ScreenScale(13))
    self:SetMouseInputEnabled(false)
end

--- Binds the header's title, its ghost numeral and the trailing meta text.
---@realm client
---@param title string
---@param index? number 1-based numeral; nil draws none.
---@param trailing? string Right-aligned meta text, such as a count.
function SECTION:SetInfo(title, index, trailing)
    self.spacedTitle = kit.Spaced(marauth.language:Translate(title))
    self.numberText = isnumber(index) and string.format("%02d", index) or nil
    self:SetTrailing(trailing)
end

--- Replaces the trailing meta text.
---@realm client
---@param trailing? string
function SECTION:SetTrailing(trailing)
    self.spacedTrailing = isstring(trailing) and trailing != "" and kit.Spaced(trailing) or nil
end

function SECTION:Think()
    kit.ApplyReveal(self)
end

function SECTION:Paint(width, height)
    if ( !isstring(self.spacedTitle) ) then return end

    local centerY = math.floor(height / 2 + ( 1 - kit.Reveal(self) ) * ScreenScale(2))
    local x = 0

    if ( self.numberText ) then
        local ghostWide = kit.TextSize(self.numberText, "marauth.kit.ghost")
        draw.SimpleText(self.numberText, "marauth.kit.ghost", 0, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, 12), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        x = ghostWide + ScreenScale(3)
    end

    local right = width - ScreenScale(0.5)
    local ruleEnd = right
    if ( self.spacedTrailing ) then
        local trailWide = kit.TextSize(self.spacedTrailing, "marauth.kit.meta")
        draw.SimpleText(self.spacedTrailing, "marauth.kit.meta", right, centerY, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        ruleEnd = right - trailWide - ScreenScale(4)
    end

    local title = kit.Ellipsize(self.spacedTitle, "marauth.kit.section", ruleEnd - x)
    local titleWide = kit.TextSize(title, "marauth.kit.section")
    draw.SimpleText(title, "marauth.kit.section", x, centerY, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local ruleStart = x + titleWide + ScreenScale(4)
    if ( ruleEnd <= ruleStart ) then return end

    marauth.render().Rect(ruleStart, centerY, ruleEnd - ruleStart, 1):Material(MARAUTH_MATERIAL_GRADIENT_LEFT):Color(255, 255, 255, 30):Draw()
end

vgui.Register("marauth.kit.section", SECTION, "Panel")

---@class marauth.kit.text : Panel
--- Wrapped prose that joins the reveal cascade. It wraps and paints its own lines and sets its own height from them whenever its width, text or font changes, so a docked block of any length always takes exactly the room it needs. A `DLabel` with auto-stretch measures its height before its width is known and keeps the wrong one. Keeps the `DLabel` methods callers use: `SetText`, `GetText`, `SetFont`, `GetFont`, `SetTextColor`, `GetTextColor`, `SetWrap`, `SetContentAlignment`, `SizeToContents`, `SizeToContentsY`.
local TEXT = {}

function TEXT:Init()
    self:SetMouseInputEnabled(false)
    self.text = ""
    self.font = "marauth.kit.body"
    self.color = MARAUTH_COLOR_WHITE_60
    self.bWrap = true
    self.align = TEXT_ALIGN_LEFT
    self.lines = { "" }
    self.lineTall = 0
end

--- Sets the text and re-measures.
---@realm client
---@param text string
function TEXT:SetText(text)
    text = tostring(text or "")
    if ( text == self.text ) then return end

    self.text = text
    self:Measure()
end

--- The current text.
---@realm client
---@return string
function TEXT:GetText()
    return self.text
end

--- Sets the font and re-measures.
---@realm client
---@param font string
function TEXT:SetFont(font)
    if ( font == self.font ) then return end

    self.font = font
    self:Measure()
end

--- The current font.
---@realm client
---@return string
function TEXT:GetFont()
    return self.font
end

--- Sets the text colour.
---@realm client
---@param color Color
function TEXT:SetTextColor(color)
    self.color = IsColor(color) and color or MARAUTH_COLOR_WHITE_60
end

--- The text colour.
---@realm client
---@return Color
function TEXT:GetTextColor()
    return self.color
end

--- Sets whether the text wraps to the panel's width; unwrapped text keeps its own line breaks only.
---@realm client
---@param bWrap boolean
function TEXT:SetWrap(bWrap)
    self.bWrap = bWrap != false
    self:Measure()
end

--- Kept for `DLabel` compatibility; the height always follows the text.
---@realm client
function TEXT:SetAutoStretchVertical()
end

--- Aligns lines left, centred or right, from a numpad-style `DLabel` alignment.
---@realm client
---@param alignment number
function TEXT:SetContentAlignment(alignment)
    local column = ( ( tonumber(alignment) or 4 ) - 1 ) % 3

    if ( column == 1 ) then
        self.align = TEXT_ALIGN_CENTER
    elseif ( column == 2 ) then
        self.align = TEXT_ALIGN_RIGHT
    else
        self.align = TEXT_ALIGN_LEFT
    end
end

--- Sizes the height to the wrapped text at the current width.
---@realm client
function TEXT:SizeToContentsY()
    self:Measure()
end

--- Sizes the panel to its widest line and the height of its lines.
---@realm client
function TEXT:SizeToContents()
    local lines = string.Explode("\n", self.text)
    local wide = 0

    for i = 1, #lines do
        wide = math.max(wide, kit.TextSize(lines[i], self.font))
    end

    self:SetWide(math.ceil(wide))
    self:Measure()
end

--- Re-wraps the text at the current width and sets the height to fit, only when something that affects it changed.
---@realm client
function TEXT:Measure()
    local width = self:GetWide()
    local key = width .. "\0" .. self.font .. "\0" .. tostring(self.bWrap) .. "\0" .. self.text
    if ( key == self.measureKey ) then return end

    self.measureKey = key

    if ( self.bWrap and width > 0 ) then
        self.lines = kit.WrapText(self.text, self.font, width)
    else
        self.lines = string.Explode("\n", self.text)
    end

    if ( #self.lines == 0 ) then
        self.lines = { "" }
    end

    local _, lineTall = kit.TextSize("Ag", self.font)
    self.lineTall = lineTall

    local tall = math.ceil(#self.lines * lineTall)
    if ( tall != self:GetTall() ) then
        self:SetTall(tall)
    end
end

function TEXT:PerformLayout()
    self:Measure()
end

function TEXT:OnSizeChanged()
    self:Measure()
end

function TEXT:Think()
    kit.ApplyReveal(self)
end

function TEXT:Paint(width)
    local x = 0
    if ( self.align == TEXT_ALIGN_CENTER ) then
        x = width / 2
    elseif ( self.align == TEXT_ALIGN_RIGHT ) then
        x = width
    end

    local y = 0
    for i = 1, #self.lines do
        draw.SimpleText(self.lines[i], self.font, x, y, self.color, self.align, TEXT_ALIGN_TOP)
        y = y + self.lineTall
    end
end

vgui.Register("marauth.kit.text", TEXT, "Panel")

---@class marauth.kit.action : marauth.button.base
--- Boxed-invert action: outlined at rest, filling toward its accent on hover with the label inverting to black, and flashing when pressed. A primary action is filled at rest. A locked action dims and swallows the click.
local ACTION = {}

AccessorFunc(ACTION, "bLocked", "Locked", FORCE_BOOL)
AccessorFunc(ACTION, "bPrimary", "Primary", FORCE_BOOL)

function ACTION:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(11))
    self:SetWide(ScreenScale(24))
    self.accent = MARAUTH_COLOR_WHITE
    self.pressTime = 0
end

--- Sets the label (letterspaced here, once) and the accent, and widens the button to fit.
---@realm client
---@param text string
---@param accent? Color Defaults to white.
function ACTION:SetAction(text, accent)
    self.spacedLabel = kit.Spaced(marauth.language:Translate(text))
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE

    self:FitToLabel()
end

--- Sets a line glyph drawn before the label (see `marauth.glyph`), and widens the button to fit it. Pass nil to drop it.
---@realm client
---@param name? string Glyph name.
function ACTION:SetGlyph(name)
    self.glyph = isstring(name) and name != "" and name or nil

    self:FitToLabel()
end

--- The side length a glyph is drawn at inside the button.
---@realm client
---@return number size
function ACTION:GetGlyphSize()
    return math.floor(self:GetTall() * 0.5)
end

--- Widens the button to its label plus its glyph, never narrowing it below a width the caller set.
---@realm client
function ACTION:FitToLabel()
    local wide = kit.LabelWidth(self.spacedLabel or "", "marauth.kit.button", ScreenScale(12))

    if ( self.glyph and marauth.glyph:Has(self.glyph) ) then
        wide = wide + self:GetGlyphSize() + ScreenScale(2)
    end

    kit.GrowToFit(self, wide)
end

--- Sets the callback fired with the button on click while unlocked.
---@realm client
---@param callback fun(button: Panel)
function ACTION:SetCallback(callback)
    self.callback = callback
end

function ACTION:OnMousePressed(code)
    if ( self:GetLocked() or code != MOUSE_LEFT ) then return end

    self.pressTime = RealTime()
    self:PlayInterfaceSound(self:GetClickSound(), 1)
    self:DoClick()
end

function ACTION:OnCursorEntered()
    if ( self:GetLocked() ) then return end

    self:PlayInterfaceSound(self:GetHoverSound(), 1)
end

function ACTION:DoClick()
    if ( !isfunction(self.callback) ) then return end

    self.callback(self)
end

function ACTION:Paint(width, height)
    local bLocked = self:GetLocked()
    local frac = kit.Hover(self, !bLocked and ( self:IsHovered() or self:GetSelected() ))
    local accent = self.accent or MARAUTH_COLOR_WHITE

    local fill = self:GetPrimary() and Lerp(frac, 235, 255) or Lerp(frac, 0, 225)
    if ( bLocked ) then
        fill = self:GetPrimary() and 40 or 0
    end

    if ( fill > 0 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(accent, fill))
    end

    local press = ( RealTime() - self.pressTime ) / 0.3
    if ( press < 1 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 120 * ( 1 - kit.Ease(press) )))
    end

    kit.Frame(width, height, ColorAlpha(accent, bLocked and 35 or Lerp(frac, 90, 230)))

    if ( !isstring(self.spacedLabel) ) then return end

    local textColor = fill > 110 and MARAUTH_COLOR_BLACK or ColorAlpha(accent, bLocked and 70 or 255)
    local glyphSize = ( self.glyph and marauth.glyph:Has(self.glyph) ) and self:GetGlyphSize() or 0

    if ( glyphSize <= 0 ) then
        draw.SimpleText(self.spacedLabel, "marauth.kit.button", width / 2, height / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    local gap = ScreenScale(2)
    local labelWide = kit.TextSize(self.spacedLabel, "marauth.kit.button")
    local x = math.floor(( width - labelWide - glyphSize - gap ) / 2)

    marauth.glyph:Draw(self.glyph, x, ( height - glyphSize ) / 2, glyphSize, textColor)
    draw.SimpleText(self.spacedLabel, "marauth.kit.button", x + glyphSize + gap, height / 2, textColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function ACTION:PaintOver()
end

vgui.Register("marauth.kit.action", ACTION, "marauth.button.base")

---@class marauth.kit.choice : marauth.button.base
--- Selectable chip for filters and small pickers: hairline box that washes toward its accent on hover and stays inverted while selected.
local CHOICE = {}

function CHOICE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(10))
    self:SetWide(ScreenScale(20))
    self.accent = MARAUTH_COLOR_WHITE
end

--- Binds the chip's label and accent and widens it to fit.
---@realm client
---@param text string
---@param accent? Color Defaults to white.
function CHOICE:SetChoice(text, accent)
    self.spacedLabel = kit.Spaced(marauth.language:Translate(text))
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE

    kit.GrowToFit(self, kit.LabelWidth(self.spacedLabel, "marauth.kit.button", ScreenScale(10)))
end

function CHOICE:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local selected = kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
    self.selectedFrac = selected

    local accent = self.accent or MARAUTH_COLOR_WHITE
    local fill = math.max(Lerp(frac, 0, 40), 225 * selected)

    if ( fill > 0 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(accent, fill))
    end

    kit.Frame(width, height, ColorAlpha(accent, math.max(Lerp(frac, 55, 170), 255 * selected)))

    if ( !isstring(self.spacedLabel) ) then return end

    local textColor = fill > 110 and MARAUTH_COLOR_BLACK or ColorAlpha(accent, Lerp(frac, 170, 255))
    draw.SimpleText(self.spacedLabel, "marauth.kit.button", width / 2, height / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function CHOICE:PaintOver()
end

vgui.Register("marauth.kit.choice", CHOICE, "marauth.button.base")

---@class marauth.kit.inline : marauth.button.base
--- Text-only inline action for list rows: a letterspaced micro label that lifts to its accent and gains a faint box on hover.
local INLINE = {}

function INLINE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(9))
    self:SetWide(ScreenScale(12))
    self.accent = MARAUTH_COLOR_WHITE
end

--- Binds the label and accent and widens the action to fit.
---@realm client
---@param text string
---@param accent? Color Defaults to white.
function INLINE:SetAction(text, accent)
    self.spacedLabel = kit.Spaced(marauth.language:Translate(text))
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE

    kit.GrowToFit(self, kit.LabelWidth(self.spacedLabel, "marauth.kit.meta", ScreenScale(6)))
end

--- Sets the callback fired with the button on click.
---@realm client
---@param callback fun(button: Panel)
function INLINE:SetCallback(callback)
    self.callback = callback
end

function INLINE:DoClick()
    if ( !isfunction(self.callback) ) then return end

    self.callback(self)
end

function INLINE:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local accent = self.accent or MARAUTH_COLOR_WHITE

    if ( frac > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(accent, 20 * frac))
        kit.Frame(width, height, ColorAlpha(accent, 110 * frac))
    end

    if ( !isstring(self.spacedLabel) ) then return end

    draw.SimpleText(self.spacedLabel, "marauth.kit.meta", width / 2, height / 2, ColorAlpha(accent, Lerp(frac, 120, 255)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function INLINE:PaintOver()
end

vgui.Register("marauth.kit.inline", INLINE, "marauth.button.base")

--- How tall a one-line row is for each pixel of its line of type, at the least.
local ROW_SINGLE_SPAN = 1.7

--- How tall a two-line row is for each pixel of its two lines of type, so the lines never touch.
local ROW_LINE_SPAN = 1.25

---@class marauth.kit.row : marauth.button.base
--- One list row: a primary line, an optional secondary line, an optional leading icon, optional right-aligned meta text and docked trailing controls. Hover sweeps a wash in from the left; a selected row keeps the wash and gains an accent bar. Rows are inert until made clickable, so their trailing controls stay the interactive parts.
local ROW = {}

AccessorFunc(ROW, "bClickable", "Clickable", FORCE_BOOL)

function ROW:Init()
    self:SetText("")
    self:SetCursor("arrow")
    self:SetTall(ScreenScale(12))
    self.inset = ScreenScale(3)
    self.accent = MARAUTH_COLOR_WHITE
    self.trailingWide = 0
end

--- Binds the row's lines and the primary line's tint, sizing the row to them (see `GetNaturalTall`) unless a height was fixed with `SetFixedTall`.
---@realm client
---@param primary string
---@param secondary? string
---@param accent? Color Defaults to white.
function ROW:SetInfo(primary, secondary, accent)
    self.primary = tostring(primary or "")
    self.secondary = isstring(secondary) and secondary != "" and secondary or nil
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE

    if ( !self.bFixedTall ) then
        self:SetTall(self:GetNaturalTall())
    end
end

--- The height the row's lines need: 12 units for one line and 16 for two, grown on screens whose shape makes the type taller than that leaves room for, such as 5:4 and 4:3.
---@realm client
---@return number tall
function ROW:GetNaturalTall()
    local _, primaryTall = kit.TextSize("Ag", "marauth.kit.body")

    if ( !self.secondary ) then
        return math.max(ScreenScale(12), math.ceil(primaryTall * ROW_SINGLE_SPAN))
    end

    local _, secondaryTall = kit.TextSize("Ag", "marauth.kit.small")

    return math.max(ScreenScale(16), math.ceil(( primaryTall + secondaryTall ) * ROW_LINE_SPAN))
end

--- Fixes the row's height so `SetInfo` stops sizing it.
---@realm client
---@param tall number
function ROW:SetFixedTall(tall)
    self.bFixedTall = true
    self:SetTall(tall)
end

--- Sets right-aligned meta text drawn just before the trailing controls, such as an age or a count.
---@realm client
---@param text? string
function ROW:SetMeta(text)
    self.meta = isstring(text) and text != "" and text or nil
end

--- Sets a leading icon, a white mask tinted at draw time. A material path is turned into its material here, so callers may pass either.
---@realm client
---@param material? IMaterial|string
---@param color? Color Defaults to the row's accent.
function ROW:SetIcon(material, color)
    self.icon = marauth.ui:GetMaterial(material)
    self.iconColor = color
end

--- Sets how far in from the left the content starts.
---@realm client
---@param inset number
function ROW:SetInset(inset)
    self.inset = inset
end

--- Makes the whole row a button: hand cursor, hover and click sounds, `DoClick` on press.
---@realm client
---@param bClickable boolean
function ROW:SetClickable(bClickable)
    self.bClickable = bClickable == true
    self:SetCursor(self.bClickable and "hand" or "arrow")
end

--- Docks a control on the row's right edge, vertically centred, and returns it.
---@realm client
---@param panel Panel
---@return Panel panel
function ROW:AddTrailing(panel)
    panel.kitTrailingTall = panel:GetTall()
    panel:SetParent(self)
    panel:Dock(RIGHT)
    panel:DockMargin(ScreenScale(2), 0, 0, 0)

    return panel
end

function ROW:PerformLayout(width, height)
    local inset = ScreenScale(2)
    local wide = 0

    for _, child in ipairs(self:GetChildren()) do
        if ( !child:IsVisible() ) then continue end

        local childTall = math.min(child.kitTrailingTall or child:GetTall(), height)
        local top = math.floor(( height - childTall ) / 2)
        local bottom = height - childTall - top
        local left, oldTop, oldRight, oldBottom = child:GetDockMargin()

        if ( oldTop != top or oldBottom != bottom or oldRight != 1 ) then
            child:DockMargin(left, top, 1, bottom)
        end

        wide = wide + child:GetWide() + left + 1
    end

    self.trailingWide = wide > 0 and wide + inset or 0
end

function ROW:OnCursorEntered()
    if ( !self.bClickable ) then return end

    self:PlayInterfaceSound(self:GetHoverSound(), 1)
end

function ROW:OnCursorExited()
end

function ROW:OnMousePressed(code)
    if ( !self.bClickable ) then return end

    self:PlayInterfaceSound(self:GetClickSound(), 1)

    if ( code == MOUSE_LEFT and self.DoClick ) then
        self:DoClick()
    elseif ( code == MOUSE_RIGHT and self.DoRightClick ) then
        self:DoRightClick()
    end
end

function ROW:Think()
    kit.ApplyReveal(self)
end

function ROW:Paint(width, height)
    local bHovered = self:IsHovered() or self:IsChildHovered()
    local frac = kit.Hover(self, bHovered or self:GetSelected())
    local selected = kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
    self.selectedFrac = selected

    kit.Wash(width, height, frac, self:GetSelected() and 16 or 10)

    if ( selected > 0.01 ) then
        marauth.render.Draw(0, 0, 0, 1, height, ColorAlpha(self.accent or MARAUTH_COLOR_WHITE, 220 * selected))
    end

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    if ( !isstring(self.primary) ) then return end

    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local x = self.inset + selected * ScreenScale(1.5)

    if ( self.icon ) then
        local size = math.floor(height * 0.5)
        surface.SetDrawColor(self.iconColor or ColorAlpha(self.accent or MARAUTH_COLOR_WHITE, Lerp(frac, 150, 255)))
        surface.SetMaterial(self.icon)
        surface.DrawTexturedRect(x, math.floor(( height - size ) / 2 + slide), size, size)
        x = x + size + ScreenScale(3)
    end

    local right = width - self.trailingWide - ScreenScale(2)

    if ( self.meta ) then
        local metaWide = kit.TextSize(self.meta, "marauth.kit.small")
        draw.SimpleText(self.meta, "marauth.kit.small", right, height / 2 + slide, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        right = right - metaWide - ScreenScale(4)
    end

    local maxWide = right - x
    local primary = kit.Ellipsize(self.primary, "marauth.kit.body", maxWide)
    local primaryColor = ColorAlpha(self.accent or MARAUTH_COLOR_WHITE, Lerp(frac, 215, 255))

    if ( !self.secondary ) then
        draw.SimpleText(primary, "marauth.kit.body", x, height / 2 + slide, primaryColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        return
    end

    draw.SimpleText(primary, "marauth.kit.body", x, height * 0.36 + slide, primaryColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(kit.Ellipsize(self.secondary, "marauth.kit.small", maxWide), "marauth.kit.small", x, height * 0.7 + slide, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function ROW:PaintOver()
end

vgui.Register("marauth.kit.row", ROW, "marauth.button.base")

---@class marauth.kit.tag : Panel
--- Small letterspaced status tag in a hairline box, tinted by its accent.
local TAG = {}

function TAG:Init()
    self:SetTall(ScreenScale(7))
    self:SetMouseInputEnabled(false)
    self.accent = MARAUTH_COLOR_WHITE_60
end

--- Binds the tag's text and accent and sizes it to fit.
---@realm client
---@param text string
---@param accent? Color Defaults to a muted white.
function TAG:SetTag(text, accent)
    self.spacedText = kit.Spaced(marauth.language:Translate(text))
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE_60
    self:SetWide(kit.LabelWidth(self.spacedText, "marauth.kit.meta", ScreenScale(5)))
end

function TAG:Paint(width, height)
    if ( !isstring(self.spacedText) ) then return end

    marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(self.accent, 18))
    kit.Frame(width, height, ColorAlpha(self.accent, 90))
    draw.SimpleText(self.spacedText, "marauth.kit.meta", width / 2, height / 2, self.accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.kit.tag", TAG, "Panel")

---@class marauth.kit.toggle : marauth.button.base
--- On/off switch: a hairline capsule with a round thumb that glides across, filling white when on. It first shows whatever value it was given in place and glides only on later changes.
local TOGGLE = {}

function TOGGLE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetSize(ScreenScale(14), ScreenScale(7))
    self.bValue = false
    self.valueFrac = 0
end

--- Sets the value, firing `OnValueChanged` unless silenced.
---@realm client
---@param bValue boolean
---@param bSilent? boolean
function TOGGLE:SetValue(bValue, bSilent)
    bValue = bValue == true
    if ( self.bValue == bValue ) then return end

    self.bValue = bValue

    if ( !bSilent ) then
        self:OnValueChanged(bValue)
    end
end

--- The current value.
---@realm client
---@return boolean
function TOGGLE:GetValue()
    return self.bValue
end

--- Called when the value changes through a click or a non-silent `SetValue`. Override it.
---@realm client
---@param bValue boolean
function TOGGLE:OnValueChanged(bValue)
end

function TOGGLE:DoClick()
    self:SetValue(!self.bValue)
end

function TOGGLE:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())

    if ( self.bPlaced ) then
        self.valueFrac = kit.Damp(self.valueFrac, self.bValue and 1 or 0)
    else
        self.valueFrac = self.bValue and 1 or 0
        self.bPlaced = true
    end

    local radius = height / 2
    marauth.render.Draw(radius, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 230 * self.valueFrac))
    marauth.render.DrawOutlined(radius, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 80, 200)), 1)

    local thumb = height - ScreenScale(2)
    local thumbX = Lerp(kit.Ease(self.valueFrac), ScreenScale(1), width - thumb - ScreenScale(1))
    local thumbColor = self.valueFrac > 0.5 and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE_80
    marauth.render.DrawCircle(thumbX + thumb / 2, height / 2, thumb, thumbColor)
end

function TOGGLE:PaintOver()
end

vgui.Register("marauth.kit.toggle", TOGGLE, "marauth.button.base")

---@class marauth.kit.progress : Panel
--- Progress rail: meta caption on the left, value text on the right, and a hairline track whose fill eases toward the target.
local PROGRESS = {}

function PROGRESS:Init()
    self:SetTall(ScreenScale(9))
    self:SetMouseInputEnabled(false)
    self.fraction = 0
    self.shown = 0
    self.accent = MARAUTH_COLOR_WHITE
end

--- Sets the target fill.
---@realm client
---@param fraction number In [0, 1].
---@param bInstant? boolean Skip the ease.
function PROGRESS:SetFraction(fraction, bInstant)
    self.fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)

    if ( bInstant ) then
        self.shown = self.fraction
    end
end

--- Sets the caption, the value text and the fill accent.
---@realm client
---@param caption? string Letterspaced on assignment.
---@param value? string Drawn as given.
---@param accent? Color Defaults to white.
function PROGRESS:SetInfo(caption, value, accent)
    self.spacedCaption = isstring(caption) and caption != "" and kit.Spaced(marauth.language:Translate(caption)) or nil
    self.value = isstring(value) and value or nil
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
end

function PROGRESS:Think()
    kit.ApplyReveal(self)
end

function PROGRESS:Paint(width, height)
    self.shown = kit.Damp(self.shown, self.fraction, MARAUTH_KIT_DAMP_SMOOTH)

    local railY = height - ScreenScale(1.5)
    local textY = ( railY - ScreenScale(1) ) / 2

    if ( self.spacedCaption ) then
        draw.SimpleText(self.spacedCaption, "marauth.kit.meta", 0, textY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if ( self.value ) then
        draw.SimpleText(self.value, "marauth.kit.meta", width - ScreenScale(0.5), textY, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    marauth.render.Draw(0, 0, railY, width, 1, MARAUTH_COLOR_WHITE_10)

    local fillWide = math.floor(width * self.shown)
    if ( fillWide > 0 ) then
        marauth.render.Draw(0, 0, railY - 1, fillWide, 2, ColorAlpha(self.accent, 230 * self.accent.a / 255))
    end
end

vgui.Register("marauth.kit.progress", PROGRESS, "Panel")

---@class marauth.kit.detail : Panel
--- Key and value on one line: a letterspaced meta caption in a fixed column, the value beside it, cut with an ellipsis when it would overflow.
local DETAIL = {}

function DETAIL:Init()
    self:SetTall(ScreenScale(10))
    self:SetMouseInputEnabled(false)
    self.labelWide = ScreenScale(48)
end

--- Binds the caption, the value and the value's colour.
---@realm client
---@param caption string
---@param value string
---@param color? Color Defaults to a bright white.
function DETAIL:SetInfo(caption, value, color)
    self.spacedCaption = kit.Spaced(marauth.language:Translate(caption))
    self.value = tostring(value or "")
    self.color = IsColor(color) and color or MARAUTH_COLOR_WHITE_80
end

--- Sets the width of the caption column, so a stack of details lines up.
---@realm client
---@param wide number
function DETAIL:SetLabelWide(wide)
    self.labelWide = wide
end

--- Width the caption needs in full, glyph and spacing included, so a stack of details can size its caption column to the longest one.
---@realm client
---@return number wide
function DETAIL:GetCaptionWide()
    local glyph = self.glyph and math.floor(ScreenScale(4)) + ScreenScale(1.5) or 0

    return glyph + kit.TextSize(self.spacedCaption or "", "marauth.kit.meta") + ScreenScale(4)
end

--- Sets a line glyph drawn before the caption (see `marauth.glyph`). Pass nil to drop it.
---@realm client
---@param name? string Glyph name.
function DETAIL:SetGlyph(name)
    self.glyph = isstring(name) and name != "" and name or nil
end

function DETAIL:Think()
    kit.ApplyReveal(self)
end

function DETAIL:Paint(width, height)
    if ( !isstring(self.spacedCaption) ) then return end

    local labelWide = math.min(self.labelWide, width - ScreenScale(16))
    local captionX = 0

    if ( self.glyph ) then
        local size = math.floor(ScreenScale(4))
        if ( marauth.glyph:Draw(self.glyph, 0, ( height - size ) / 2, size, MARAUTH_COLOR_WHITE_40) ) then
            captionX = size + ScreenScale(1.5)
        end
    end

    draw.SimpleText(kit.Ellipsize(self.spacedCaption, "marauth.kit.meta", labelWide - captionX - ScreenScale(2)), "marauth.kit.meta", captionX, height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(kit.Ellipsize(self.value, "marauth.kit.body", width - labelWide), "marauth.kit.body", labelWide, height / 2, self.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.kit.detail", DETAIL, "Panel")

---@class marauth.kit.back : marauth.button.base
--- Back link for drill-down views: a left arrow and a letterspaced label that brighten, with the arrow nudging left, on hover.
local BACK = {}

function BACK:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(10))
    self:SetClickSound(MARAUTH_SOUNDS_UI_BACK)
    self:SetLabel(marauth.language:Get("kit.back"))
end

--- Sets the label and sizes the link to fit.
---@realm client
---@param text string
function BACK:SetLabel(text)
    self.spacedLabel = kit.Spaced(marauth.language:Translate(text))
    self:SetWide(kit.LabelWidth(self.spacedLabel, "marauth.kit.nav", ScreenScale(10)))
end

--- Sets the callback fired on click.
---@realm client
---@param callback fun(button: Panel)
function BACK:SetCallback(callback)
    self.callback = callback
end

function BACK:DoClick()
    if ( !isfunction(self.callback) ) then return end

    self.callback(self)
end

function BACK:Think()
    kit.ApplyReveal(self)
end

function BACK:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local color = ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 120, 255))
    local arrowX = ScreenScale(1) - frac * ScreenScale(1)

    draw.SimpleText("\xE2\x86\x90", "marauth.kit.nav", arrowX, height / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(self.spacedLabel or "", "marauth.kit.nav", ScreenScale(8), height / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function BACK:PaintOver()
end

vgui.Register("marauth.kit.back", BACK, "marauth.button.base")

---@class marauth.kit.hero : Panel
--- Page heading: a letterspaced eyebrow over a display title that wraps to the width it is given, with an optional lead paragraph beneath.
local HERO = {}

function HERO:Init()
    self:SetMouseInputEnabled(false)
    self.titleLines = {}
    self.bodyLines = {}
end

--- Binds the eyebrow, the title and the lead paragraph.
---@realm client
---@param title string
---@param eyebrow? string
---@param body? string
function HERO:SetInfo(title, eyebrow, body)
    self.title = tostring(title or "")
    self.spacedEyebrow = isstring(eyebrow) and eyebrow != "" and kit.Spaced(marauth.language:Translate(eyebrow)) or nil
    self.body = isstring(body) and body != "" and body or nil
    self.layoutWide = nil
    self:InvalidateLayout(true)
end

function HERO:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.titleLines = kit.WrapText(self.title or "", "marauth.kit.display", width)
    self.bodyLines = self.body and kit.WrapText(self.body, "marauth.kit.body", width) or {}

    local _, titleTall = kit.TextSize("A", "marauth.kit.display")
    local _, bodyTall = kit.TextSize("A", "marauth.kit.body")
    local tall = #self.titleLines * titleTall

    if ( self.spacedEyebrow ) then
        tall = tall + ScreenScale(8)
    end

    if ( #self.bodyLines > 0 ) then
        tall = tall + ScreenScale(3) + #self.bodyLines * bodyTall
    end

    self.titleTall = titleTall
    self.bodyTall = bodyTall
    self:SetTall(math.ceil(tall + ScreenScale(2)))
end

function HERO:Think()
    kit.ApplyReveal(self)
end

function HERO:Paint(width, height)
    local y = ( 1 - kit.Reveal(self) ) * ScreenScale(3)

    if ( self.spacedEyebrow ) then
        draw.SimpleText(self.spacedEyebrow, "marauth.kit.meta", 0, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ScreenScale(8)
    end

    for i = 1, #self.titleLines do
        draw.SimpleText(self.titleLines[i], "marauth.kit.display", 0, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ( self.titleTall or 0 )
    end

    if ( #self.bodyLines == 0 ) then return end

    y = y + ScreenScale(3)

    for i = 1, #self.bodyLines do
        draw.SimpleText(self.bodyLines[i], "marauth.kit.body", 0, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ( self.bodyTall or 0 )
    end
end

vgui.Register("marauth.kit.hero", HERO, "Panel")

---@class marauth.kit.empty : Panel
--- Empty state: a centred letterspaced title with an explanatory line beneath, for a list or page with nothing to show.
local EMPTY = {}

function EMPTY:Init()
    self:SetMouseInputEnabled(false)
    self:SetTall(ScreenScale(40))
    self.lines = {}
end

--- Binds the title and the explanation.
---@realm client
---@param title string
---@param body? string
function EMPTY:SetInfo(title, body)
    self.spacedTitle = kit.Spaced(marauth.language:Translate(title))
    self.body = isstring(body) and marauth.language:Translate(body) or nil
    self.layoutWide = nil
end

function EMPTY:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width
    self.lines = self.body and kit.WrapText(self.body, "marauth.kit.small", math.min(width, ScreenScale(180))) or {}
end

function EMPTY:Think()
    kit.ApplyReveal(self)
end

function EMPTY:Paint(width, height)
    local _, lineTall = kit.TextSize("A", "marauth.kit.small")
    local blockTall = ScreenScale(8) + #self.lines * lineTall
    local y = ( height - blockTall ) / 2

    kit.Rule(width * 0.3, y - ScreenScale(4), width * 0.4, MARAUTH_COLOR_WHITE_10)
    draw.SimpleText(self.spacedTitle or "", "marauth.kit.section", width / 2, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

    y = y + ScreenScale(8)

    for i = 1, #self.lines do
        draw.SimpleText(self.lines[i], "marauth.kit.small", width / 2, y, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        y = y + lineTall
    end
end

vgui.Register("marauth.kit.empty", EMPTY, "Panel")

--- Whether the pause menu has just opened over a control that listens for Escape, closing it again. GMod hands Escape to the pause menu instead of to `OnKeyCodePressed`, so a control that cancels on Escape calls this from `Think` while it listens.
---@realm client
---@return boolean bTaken True when the pause menu was open and has been closed.
function kit.TakeEscape()
    if ( !gui.IsGameUIVisible() ) then return false end

    gui.HideGameUI()

    return true
end

--- The name a key, mouse button or wheel code is shown by, uppercased, or the phrase for "None" when nothing is bound.
---@realm client
---@param code number A `KEY_*`, `MOUSE_*` or other button code.
---@return string name
function kit.KeyName(code)
    code = tonumber(code) or 0
    if ( code <= 0 ) then return marauth.language:Get("kit.key.none") end

    local name = input.GetKeyName(code)
    if ( !isstring(name) or name == "" ) then return marauth.language:Get("kit.key.none") end

    return string.upper(name)
end

---@class marauth.kit.slider : EditablePanel
--- Number slider: the value on the left, then a hairline track whose filled part runs to a round thumb. Pressing anywhere on the track sets the value and dragging carries it; clicking the number opens a field to type an exact value. Values clamp to the range, snap to the step and round to the decimals, and `OnValueChanged` fires only when the rounded value moves.
local SLIDER = {}

--- Gap, in `ScreenScale` units, between the number and the track.
local SLIDER_GAP = 3

--- Room, in `ScreenScale` units, kept at either end of the track so the thumb never clips.
local SLIDER_THUMB_ROOM = 2.5

--- Narrowest the number's column gets, in `ScreenScale` units.
local SLIDER_READOUT = 13

local TextEntryBase = baseclass.Get("DTextEntry")

function SLIDER:Init()
    self:SetCursor("hand")
    self:SetMouseInputEnabled(true)
    self:SetSize(ScreenScale(80), ScreenScale(9))

    self.min = 0
    self.max = 1
    self.decimals = 2
    self.value = 0
    self.shown = 0
    self.bDragging = false

    self:MeasureReadout()
end

--- Sets the range, the snap step and the decimals the value rounds to and is shown with.
---@realm client
---@param min number
---@param max number
---@param step? number Snap increment; nil or zero leaves the value free.
---@param decimals? number Decimal places; defaults to none.
function SLIDER:SetRange(min, max, step, decimals)
    self.min = tonumber(min) or 0
    self.max = math.max(self.min, tonumber(max) or self.min)
    self.step = ( isnumber(step) and step > 0 ) and step or nil
    self.decimals = math.max(0, math.floor(tonumber(decimals) or 0))

    self:MeasureReadout()
    self.value = self:Snap(self.value)
    self.shown = self:GetFraction()
end

--- Clamps a value to the range, snaps it to the step and rounds it to the decimals.
---@realm client
---@param value any
---@return number value
function SLIDER:Snap(value)
    value = math.Clamp(tonumber(value) or self.min, self.min, self.max)

    if ( self.step ) then
        value = math.Clamp(self.min + math.Round(( value - self.min ) / self.step) * self.step, self.min, self.max)
    end

    return math.Round(value, self.decimals)
end

--- Sets the value, firing `OnValueChanged` unless silenced or unchanged once snapped.
---@realm client
---@param value number
---@param bSilent? boolean
function SLIDER:SetValue(value, bSilent)
    value = self:Snap(value)
    if ( value == self.value ) then return end

    self.value = value

    if ( !bSilent ) then
        self:OnValueChanged(value)
    end
end

--- The current value.
---@realm client
---@return number
function SLIDER:GetValue()
    return self.value
end

--- Called when the value changes through the track, the typed field or a non-silent `SetValue`. Override it.
---@realm client
---@param value number
function SLIDER:OnValueChanged(value)
end

--- Whether the thumb is being dragged, so whatever feeds the slider can leave it alone until it lands.
---@realm client
---@return boolean
function SLIDER:IsDragging()
    return self.bDragging
end

--- Formats a value the way the slider shows it, with exactly as many decimals as it rounds to.
---@realm client
---@param value number
---@return string text
function SLIDER:FormatValue(value)
    return string.format("%." .. self.decimals .. "f", tonumber(value) or 0)
end

--- Sizes the number's column to the widest value the range can show, and never narrower than `SLIDER_READOUT` units, so the track never shifts as the value changes and sliders stacked in a list line up.
---@realm client
function SLIDER:MeasureReadout()
    local minWide = kit.TextSize(self:FormatValue(self.min), "marauth.kit.small")
    local maxWide = kit.TextSize(self:FormatValue(self.max), "marauth.kit.small")

    self.readoutWide = math.ceil(math.max(minWide + ScreenScale(2), maxWide + ScreenScale(2), ScreenScale(SLIDER_READOUT)))
end

--- The track's left edge and width inside the slider.
---@realm client
---@return number x
---@return number wide
function SLIDER:GetTrackBounds()
    local x = self.readoutWide + ScreenScale(SLIDER_GAP + SLIDER_THUMB_ROOM)

    return x, math.max(0, self:GetWide() - x - ScreenScale(SLIDER_THUMB_ROOM))
end

--- How far along the range the value sits, from 0 to 1.
---@realm client
---@return number fraction
function SLIDER:GetFraction()
    if ( self.max <= self.min ) then return 0 end

    return math.Clamp(( self.value - self.min ) / ( self.max - self.min ), 0, 1)
end

--- Sets the value under the cursor's position along the track.
---@realm client
function SLIDER:SetValueFromCursor()
    local trackX, trackWide = self:GetTrackBounds()
    if ( trackWide <= 0 ) then return end

    local x = self:CursorPos()
    local fraction = math.Clamp(( x - trackX ) / trackWide, 0, 1)

    self:SetValue(self.min + fraction * ( self.max - self.min ))
end

function SLIDER:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    if ( IsValid(self.entry) ) then
        self:ApplyEntry(self.entry)
    end

    local x = self:CursorPos()
    if ( x < self.readoutWide + ScreenScale(SLIDER_GAP * 0.5) ) then
        self:OpenEntry()
        return
    end

    self.bDragging = true
    self:MouseCapture(true)
    self:SetValueFromCursor()
end

function SLIDER:OnMouseReleased()
    self:StopDragging()
end

function SLIDER:OnCursorMoved()
    if ( !self.bDragging ) then return end

    self:SetValueFromCursor()
end

--- Lets go of the thumb.
---@realm client
function SLIDER:StopDragging()
    if ( !self.bDragging ) then return end

    self.bDragging = false
    self:MouseCapture(false)
end

--- Opens a field over the number to type an exact value, applied on Enter, when the field loses focus, or on a click anywhere else.
---@realm client
function SLIDER:OpenEntry()
    if ( IsValid(self.entry) ) then
        self.entry:RequestFocus()
        return
    end

    local entry = self:Add("DTextEntry")
    kit.StyleEntry(entry)
    entry:SetFont("marauth.kit.small")
    entry:SetNumeric(true)
    entry:SetPos(0, 0)
    entry:SetSize(self.readoutWide + ScreenScale(SLIDER_GAP), self:GetTall())
    entry:SetText(self:FormatValue(self.value))
    entry:SelectAllOnFocus()

    entry.OnEnter = function(this)
        self:ApplyEntry(this)
    end

    entry.OnLoseFocus = function(this)
        TextEntryBase.OnLoseFocus(this)
        self:ApplyEntry(this)
    end

    self.entry = entry
    self.entryOpened = RealTime()
    entry:RequestFocus()
end

--- Applies what was typed, clamped and snapped, and closes the field. Guarded, because Enter is followed by the field losing focus.
---@realm client
---@param entry Panel The field opened by `OpenEntry`.
function SLIDER:ApplyEntry(entry)
    if ( !IsValid(entry) or entry.bApplied ) then return end

    entry.bApplied = true

    local value = tonumber(entry:GetText())
    if ( value != nil ) then
        self:SetValue(value)
    end

    entry:Remove()
    self.entry = nil
end

--- Lets go of a thumb whose release happened somewhere the slider never heard about, and applies a typed value once the player clicks away from the field.
---@realm client
function SLIDER:Think()
    if ( self.bDragging and !input.IsMouseDown(MOUSE_LEFT) ) then
        self:StopDragging()
    end

    local entry = self.entry
    if ( !IsValid(entry) or entry:IsHovered() or RealTime() - ( self.entryOpened or 0 ) < 0.15 ) then return end
    if ( !input.IsMouseDown(MOUSE_LEFT) and !input.IsMouseDown(MOUSE_RIGHT) ) then return end

    self:ApplyEntry(entry)
end

function SLIDER:Paint(width, height)
    local bEditing = IsValid(self.entry)
    local frac = kit.Hover(self, self.bDragging or bEditing or self:IsHovered())
    local fraction = self:GetFraction()

    if ( !self.bPlaced or self.bDragging ) then
        self.shown = fraction
        self.bPlaced = true
    else
        self.shown = kit.Damp(self.shown, fraction)
    end

    local trackX, trackWide = self:GetTrackBounds()
    local centerY = math.floor(height / 2)
    local thumbX = trackX + trackWide * self.shown

    marauth.render.Draw(0, trackX, centerY, trackWide, 1, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 40, 70)))

    local fillWide = math.floor(thumbX - trackX)
    if ( fillWide > 0 ) then
        marauth.render.Draw(0, trackX, centerY - 1, fillWide, 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 180, 240)))
    end

    marauth.render.DrawCircle(thumbX, centerY, ScreenScale(3) + ScreenScale(1.5) * frac, MARAUTH_COLOR_WHITE)

    if ( bEditing ) then return end

    draw.SimpleText(self:FormatValue(self.value), "marauth.kit.small", self.readoutWide, height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 150, 240)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.kit.slider", SLIDER, "EditablePanel")

---@class marauth.kit.keybind : marauth.button.base
--- Key binding button: a hairline key cap naming the bound key. Clicking it listens, and the next key, mouse button or wheel turn becomes the value; Escape or a click anywhere else stops listening and keeps the old one. Right-click restores the default, when one is set. Sizes itself to its label.
local KEYBIND = {}

function KEYBIND:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(10))

    self.value = 0
    self.bCapturing = false
    self.captureStart = 0
    self.spacedListen = kit.Spaced(marauth.language:Get("kit.key.listening"))

    self:RefreshLabel()
end

--- Sets the bound code, firing `OnValueChanged` unless silenced or unchanged.
---@realm client
---@param code number
---@param bSilent? boolean
function KEYBIND:SetValue(code, bSilent)
    code = math.floor(tonumber(code) or 0)
    if ( code == self.value ) then return end

    self.value = code
    self:RefreshLabel()

    if ( !bSilent ) then
        self:OnValueChanged(code)
    end
end

--- The bound code.
---@realm client
---@return number
function KEYBIND:GetValue()
    return self.value
end

--- Called when a new code is bound or the default is restored. Override it.
---@realm client
---@param code number
function KEYBIND:OnValueChanged(code)
end

--- Sets the code a right-click restores; nil turns the reset off.
---@realm client
---@param code? number
function KEYBIND:SetDefault(code)
    self.default = tonumber(code)
end

--- Whether the button is waiting for a key.
---@realm client
---@return boolean
function KEYBIND:IsCapturing()
    return self.bCapturing
end

--- Called when the button starts or stops listening. Override it, for example to change its tooltip.
---@realm client
---@param bCapturing boolean
function KEYBIND:OnCaptureChanged(bCapturing)
end

--- Rebuilds the label from the bound code and sizes the button to fit it or the listening prompt, whichever is wider.
---@realm client
function KEYBIND:RefreshLabel()
    self.spacedLabel = kit.Spaced(kit.KeyName(self.value))

    local labelWide = kit.LabelWidth(self.spacedLabel, "marauth.kit.button", ScreenScale(10))
    local listenWide = kit.LabelWidth(self.spacedListen, "marauth.kit.button", ScreenScale(10))
    local wide = math.floor(math.Clamp(math.max(labelWide, listenWide), ScreenScale(28), ScreenScale(64)))
    if ( wide == self:GetWide() ) then return end

    self:SetWide(wide)
    self:InvalidateParent()
end

--- Starts listening for the next key, mouse button or wheel turn.
---@realm client
function KEYBIND:StartCapture()
    if ( self.bCapturing ) then return end

    self.bCapturing = true
    self.captureStart = RealTime()
    self:SetKeyboardInputEnabled(true)
    self:RequestFocus()
    self:OnCaptureChanged(true)
end

--- Stops listening without changing the binding.
---@realm client
function KEYBIND:StopCapture()
    if ( !self.bCapturing ) then return end

    self.bCapturing = false
    self:SetKeyboardInputEnabled(false)
    self:OnCaptureChanged(false)
end

--- Binds a code heard while listening and stops listening.
---@realm client
---@param code number
function KEYBIND:Capture(code)
    self:StopCapture()
    self:SetValue(code)
end

function KEYBIND:DoClick()
    self:StartCapture()
end

--- Restores the default binding.
---@realm client
function KEYBIND:DoRightClick()
    if ( self.default == nil ) then return end

    self:SetValue(self.default)
end

function KEYBIND:OnMousePressed(code)
    if ( !self.bCapturing ) then
        return baseclass.Get("marauth.button.base").OnMousePressed(self, code)
    end

    self:PlayInterfaceSound(self:GetClickSound(), 1)
    self:Capture(code)
end

function KEYBIND:OnKeyCodePressed(code)
    if ( !self.bCapturing ) then return end

    if ( code == KEY_ESCAPE ) then
        self:StopCapture()
    else
        self:Capture(code)
    end

    return true
end

function KEYBIND:OnMouseWheeled(delta)
    if ( !self.bCapturing ) then return end

    self:Capture(delta > 0 and MOUSE_WHEEL_UP or MOUSE_WHEEL_DOWN)

    return true
end

function KEYBIND:OnFocusChanged(bGained)
    if ( bGained ) then return end

    self:StopCapture()
end

--- Stops listening on Escape, which reaches the pause menu instead of the button, and on a click anywhere else.
---@realm client
function KEYBIND:Think()
    if ( !self.bCapturing ) then return end

    if ( kit.TakeEscape() ) then
        self:StopCapture()
        return
    end

    if ( RealTime() - self.captureStart < 0.15 or self:IsHovered() ) then return end
    if ( !input.IsMouseDown(MOUSE_LEFT) and !input.IsMouseDown(MOUSE_RIGHT) ) then return end

    self:StopCapture()
end

function KEYBIND:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered() and !self.bCapturing)
    local listen = kit.Damp(self.listenFrac or 0, self.bCapturing and 1 or 0)
    self.listenFrac = listen

    local pulse = 0.5 + 0.5 * math.sin(RealTime() * 5)
    local fill = Lerp(frac, 0, 225) * ( 1 - listen )

    if ( fill > 0.5 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, fill))
    end

    if ( listen > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, ( 10 + 16 * pulse ) * listen))
    end

    kit.Frame(width, height, ColorAlpha(MARAUTH_COLOR_WHITE, math.max(Lerp(frac, 90, 230), Lerp(listen, 0, 140 + 115 * pulse))))

    if ( self.bCapturing ) then
        draw.SimpleText(kit.Ellipsize(self.spacedListen, "marauth.kit.button", width - ScreenScale(4)), "marauth.kit.button", width / 2, height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, 150 + 105 * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    local textColor = fill > 110 and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE
    draw.SimpleText(kit.Ellipsize(self.spacedLabel or "", "marauth.kit.button", width - ScreenScale(4)), "marauth.kit.button", width / 2, height / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function KEYBIND:PaintOver()
end

vgui.Register("marauth.kit.keybind", KEYBIND, "marauth.button.base")

---@class marauth.kit.segments : marauth.button.base
--- A short set of choices for one value, side by side as letterspaced labels split by faint hairlines, with a marker that glides to the chosen one, like the strip on the privilege rows in the Admin tab. For a set too long to fit, use `marauth.kit.dropdown`. Sizes itself to its labels.
local SEGMENTS = {}

--- Padding, in `ScreenScale` units, around each label, both sides together.
local SEGMENTS_PAD = 6

--- Narrowest a segment gets, in `ScreenScale` units, so a one-character label still makes a fair target.
local SEGMENTS_MIN = 10

function SEGMENTS:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(10))

    self.entries = {}
    self.contentWide = 0
    self.markerX = 0
    self.markerWide = 0
    self.bMarkerPlaced = false
    self.pressTime = 0
end

--- Replaces the choices, each `{ id, name }`, and sizes the strip to fit them.
---@realm client
---@param entries table
function SEGMENTS:SetChoices(entries)
    self.entries = {}

    local x = 0
    for i = 1, #entries do
        local label = kit.Spaced(tostring(entries[i].name))
        local wide = math.ceil(math.max(kit.TextSize(label, "marauth.kit.meta") + ScreenScale(SEGMENTS_PAD), ScreenScale(SEGMENTS_MIN)))

        self.entries[i] = { id = entries[i].id, label = label, x = x, wide = wide }
        x = x + wide
    end

    self.contentWide = x
    self.bMarkerPlaced = false
    self:SetWide(x)
end

--- The width every label needs side by side.
---@realm client
---@return number wide
function SEGMENTS:GetContentWide()
    return self.contentWide
end

--- Selects the choice with an id, firing `OnValueChanged` unless silenced or unchanged. An id no choice carries leaves the marker off.
---@realm client
---@param id any
---@param bSilent? boolean
function SEGMENTS:SetValue(id, bSilent)
    if ( self.bValueSet and id == self.value ) then return end

    self.value = id
    self.bValueSet = true

    if ( !bSilent ) then
        self:OnValueChanged(id)
    end
end

--- The selected id.
---@realm client
---@return any
function SEGMENTS:GetValue()
    return self.value
end

--- Called when a choice is picked or a non-silent `SetValue` changes the selection. Override it.
---@realm client
---@param id any
function SEGMENTS:OnValueChanged(id)
end

--- The choice under a local x position, if any.
---@realm client
---@param x number
---@return table|nil entry
function SEGMENTS:GetEntryAt(x)
    for i = 1, #self.entries do
        local entry = self.entries[i]
        if ( x >= entry.x and x < entry.x + entry.wide ) then return entry end
    end
end

--- The selected choice, when the value is one of them.
---@realm client
---@return table|nil entry
function SEGMENTS:GetSelectedEntry()
    if ( !self.bValueSet ) then return nil end

    for i = 1, #self.entries do
        if ( self.entries[i].id == self.value ) then return self.entries[i] end
    end
end

function SEGMENTS:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    local entry = self:GetEntryAt(self:CursorPos())
    if ( !entry or ( self.bValueSet and entry.id == self.value ) ) then return end

    self:PlayInterfaceSound(self:GetClickSound(), 1)
    self.pressTime = RealTime()
    self:SetValue(entry.id)
end

--- Glides the marker to the selected choice; the first time it lands there at once.
---@realm client
function SEGMENTS:Think()
    local selected = self:GetSelectedEntry()
    if ( !selected ) then
        self.bMarkerPlaced = false
        return
    end

    if ( !self.bMarkerPlaced ) then
        self.markerX, self.markerWide = selected.x, selected.wide
        self.bMarkerPlaced = true
        return
    end

    self.markerX = kit.Damp(self.markerX, selected.x)
    self.markerWide = kit.Damp(self.markerWide, selected.wide)
end

function SEGMENTS:Paint(width, height)
    local hovered = self:IsHovered() and self:GetEntryAt(self:CursorPos()) or nil
    local selected = self:GetSelectedEntry()
    local boxTall = ScreenScale(8)
    local boxY = math.floor(( height - boxTall ) / 2)
    local ruleTall = math.floor(boxTall * 0.6)

    for i = 2, #self.entries do
        marauth.render.Draw(0, self.entries[i].x, math.floor(( height - ruleTall ) / 2), 1, ruleTall, MARAUTH_COLOR_WHITE_20)
    end

    if ( selected and self.bMarkerPlaced ) then
        marauth.render.Draw(0, math.floor(self.markerX), boxY, math.floor(self.markerWide), boxTall, ColorAlpha(MARAUTH_COLOR_WHITE, 215))
        marauth.render.DrawOutlined(0, math.floor(self.markerX), boxY, math.floor(self.markerWide), boxTall, ColorAlpha(MARAUTH_COLOR_WHITE, 230), 1)

        local press = ( RealTime() - self.pressTime ) / 0.3
        if ( press < 1 ) then
            marauth.render.Draw(0, math.floor(self.markerX), boxY, math.floor(self.markerWide), boxTall, ColorAlpha(MARAUTH_COLOR_WHITE, 90 * ( 1 - kit.Ease(press) )))
        end
    end

    for i = 1, #self.entries do
        local entry = self.entries[i]
        local cover = self:GetMarkerCover(entry)
        local tint = 255 * ( 1 - cover )
        local alpha = Lerp(cover, entry == hovered and 255 or 102, 255)

        draw.SimpleText(entry.label, "marauth.kit.meta", entry.x + entry.wide / 2, height / 2, Color(tint, tint, tint, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- How much of a segment the marker covers, from 0 to 1, so a label darkens as the marker slides under it instead of flipping at once.
---@realm client
---@param entry table
---@return number cover
function SEGMENTS:GetMarkerCover(entry)
    if ( !self.bMarkerPlaced or !self:GetSelectedEntry() ) then return 0 end

    local overlap = math.min(self.markerX + self.markerWide, entry.x + entry.wide) - math.max(self.markerX, entry.x)

    return math.Clamp(overlap / entry.wide, 0, 1)
end

function SEGMENTS:PaintOver()
end

vgui.Register("marauth.kit.segments", SEGMENTS, "marauth.button.base")

---@class marauth.kit.dropdown : marauth.button.base
--- Choice field for a list too long for `marauth.kit.segments`: the chosen entry over an underline, with a chevron that turns over while the list is open. Clicking opens every entry in a list beneath it; picking one closes the list and fires `OnValueChanged`, and Escape or a click anywhere else closes it unchanged.
local DROPDOWN = {}

function DROPDOWN:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetSize(ScreenScale(70), ScreenScale(10))

    self.choices = {}
    self.label = ""
    self.openFrac = 0
    self.preferredWide = self:GetWide()
end

--- Replaces the entries, each `{ id, name, description? }`, and works out the width that shows the longest name whole.
---@realm client
---@param entries table
function DROPDOWN:SetChoices(entries)
    self.choices = istable(entries) and entries or {}

    local widest = 0
    for i = 1, #self.choices do
        local nameWide = kit.TextSize(tostring(self.choices[i].name), "marauth.kit.small")
        widest = math.max(widest, nameWide)
    end

    self.preferredWide = math.ceil(math.max(widest + ScreenScale(12), ScreenScale(40)))
    self:RefreshLabel()
end

--- The width that shows the longest entry whole.
---@realm client
---@return number wide
function DROPDOWN:GetPreferredWide()
    return self.preferredWide
end

--- Selects an entry by id, firing `OnValueChanged` unless silenced or unchanged. An id no entry carries is shown as it is.
---@realm client
---@param id any
---@param bSilent? boolean
function DROPDOWN:SetValue(id, bSilent)
    if ( self.bValueSet and id == self.value ) then return end

    self.value = id
    self.bValueSet = true
    self:RefreshLabel()

    if ( !bSilent ) then
        self:OnValueChanged(id)
    end
end

--- The selected id.
---@realm client
---@return any
function DROPDOWN:GetValue()
    return self.value
end

--- Called when an entry is picked or a non-silent `SetValue` changes the selection. Override it.
---@realm client
---@param id any
function DROPDOWN:OnValueChanged(id)
end

--- Sets the shown text to the selected entry's name.
---@realm client
function DROPDOWN:RefreshLabel()
    for i = 1, #self.choices do
        if ( self.choices[i].id == self.value ) then
            self.label = tostring(self.choices[i].name)
            return
        end
    end

    self.label = self.value != nil and tostring(self.value) or ""
end

--- Whether the list is open.
---@realm client
---@return boolean
function DROPDOWN:IsOpen()
    return IsValid(self.list) and !self.list.bClosing
end

--- Opens the list under the field.
---@realm client
function DROPDOWN:OpenList()
    if ( self:IsOpen() or self.choices[1] == nil ) then return end

    self.list = vgui.Create("marauth.kit.dropdown.list")
    self.list:Setup(self)
end

--- Closes the list, if it is open.
---@realm client
function DROPDOWN:CloseList()
    if ( !IsValid(self.list) ) then return end

    self.list:Close()
end

function DROPDOWN:DoClick()
    if ( self:IsOpen() ) then
        self:CloseList()
        return
    end

    self:OpenList()
end

function DROPDOWN:OnRemove()
    self:CloseList()
end

function DROPDOWN:Paint(width, height)
    local bOpen = self:IsOpen()
    local frac = kit.Hover(self, self:IsHovered() or bOpen)
    self.openFrac = kit.Damp(self.openFrac, bOpen and 1 or 0)

    local chevronWide = ScreenScale(2)
    local chevronX = width - ScreenScale(1) - chevronWide
    local centerY = math.floor(height / 2)
    local textWide = chevronX - ScreenScale(4)

    draw.SimpleText(kit.Ellipsize(self.label, "marauth.kit.small", textWide), "marauth.kit.small", ScreenScale(1), centerY, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 200, 255)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local tip = ScreenScale(1) * ( 1 - 2 * kit.Ease(self.openFrac) )
    surface.SetDrawColor(255, 255, 255, Lerp(frac, 110, 255))
    surface.DrawLine(chevronX, centerY - tip, chevronX + chevronWide, centerY + tip)
    surface.DrawLine(chevronX + chevronWide, centerY + tip, chevronX + chevronWide * 2, centerY - tip)

    marauth.render.Draw(0, 0, height - 1, width, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 + 30 * frac))

    if ( self.openFrac <= 0.01 ) then return end

    local lineWide = width * kit.Ease(self.openFrac)
    marauth.render.Draw(0, ( width - lineWide ) / 2, height - 1, lineWide, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 200 * self.openFrac))
end

function DROPDOWN:PaintOver()
end

vgui.Register("marauth.kit.dropdown", DROPDOWN, "marauth.button.base")

---@class marauth.kit.dropdown.list : EditablePanel
--- The open list of a `marauth.kit.dropdown`: a transparent catcher across the screen that closes on any click outside, holding the entries as kit rows in a near-black panel that drops in under the field, or rises above it when there is no room below.
local LIST = {}

--- Most entries a dropdown list shows before it scrolls.
local LIST_VISIBLE = 8

--- Height, in `ScreenScale` units, of one entry in the list.
local LIST_ROW = 12

function LIST:Init()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)

    self.openFrac = 0
    self.bClosing = false
    self.anchorX = 0
    self.anchorY = 0

    self.panel = self:Add("EditablePanel")
    self.panel:DockPadding(ScreenScale(1), ScreenScale(1), ScreenScale(1), ScreenScale(1))
    self.panel:SetAlpha(0)
    self.panel.Paint = self.PaintPanel
    self.panel.OnMousePressed = self.SwallowPress

    self.page = self.panel:Add("marauth.kit.page")
    self.page:Dock(FILL)
    self.page:SetEdgePadding(0, 0)
end

--- Fills the list from its dropdown's entries, marks the selected one, sizes the panel and places it by the field.
---@realm client
---@param owner Panel The `marauth.kit.dropdown` that opened it.
function LIST:Setup(owner)
    self.owner = owner
    self:MakePopup()
    self:SetKeyboardInputEnabled(true)

    local rowTall = ScreenScale(LIST_ROW)
    local widest = owner:GetWide()
    local selected

    for i = 1, #owner.choices do
        local entry = owner.choices[i]
        local name = tostring(entry.name)
        local bSelected = owner.bValueSet == true and entry.id == owner.value

        local row = kit.Row(self.page, name, nil, {
            bSelected = bSelected,
            onClick = function()
                self:Pick(entry.id)
            end,
        })

        row:SetFixedTall(rowTall)
        row.fRevealStart = nil

        if ( isstring(entry.description) and entry.description != "" ) then
            kit.Tip(row, name, entry.description)
        end

        if ( bSelected ) then
            selected = row
        end

        widest = math.max(widest, kit.LabelWidth(name, "marauth.kit.body", ScreenScale(12)))
    end

    local visible = math.min(#owner.choices, LIST_VISIBLE)
    self.panel:SetSize(math.min(math.ceil(widest), ScrW() - ScreenScale(8)), visible * rowTall + ScreenScale(2))
    self:Place()
    self:RevealSelected(selected)
end

--- Lays the list out at once and scrolls the selected entry into view, for a list longer than it shows.
---@realm client
---@param row? Panel
function LIST:RevealSelected(row)
    self.panel:InvalidateLayout(true)
    self.page:InvalidateLayout(true)
    self.page:GetCanvas():InvalidateLayout(true)
    self.page:InvalidateLayout(true)

    if ( !IsValid(row) ) then return end

    local _, y = self.page:GetCanvas():GetChildPosition(row)
    local visible = self.page:GetTall()
    if ( y + row:GetTall() <= visible ) then return end

    self.page:JumpTo(y + row:GetTall() - visible)
end

--- Works out where the panel sits: right-aligned under the field, or above it when the screen ends first.
---@realm client
function LIST:Place()
    local owner = self.owner
    local x, y = owner:LocalToScreen(0, 0)
    local wide, tall = self.panel:GetSize()
    local margin = ScreenScale(2)
    local below = y + owner:GetTall() + ScreenScale(1)

    self.bAbove = below + tall > ScrH() - margin
    self.anchorX = math.floor(math.Clamp(x + owner:GetWide() - wide, margin, math.max(margin, ScrW() - wide - margin)))
    self.anchorY = math.floor(self.bAbove and math.max(margin, y - tall - ScreenScale(1)) or below)
    self.panel:SetPos(self.anchorX, self.anchorY)
end

--- Picks an entry, closing the list before the dropdown reports the change.
---@realm client
---@param id any
function LIST:Pick(id)
    if ( self.bClosing ) then return end

    local owner = self.owner
    self:Close()

    if ( IsValid(owner) ) then
        owner:SetValue(id)
    end
end

--- Fades the list out and removes it. Safe to call more than once.
---@realm client
function LIST:Close()
    if ( self.bClosing ) then return end

    self.bClosing = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
end

--- Paints the panel behind the entries.
---@realm client
---@param panel Panel
---@param width number
---@param height number
function LIST.PaintPanel(panel, width, height)
    marauth.render.Draw(4, 0, 0, width, height, MARAUTH_COLOR_BLACK)
    marauth.render.DrawOutlined(4, 0, 0, width, height, MARAUTH_COLOR_WHITE_10, 1)
end

--- Keeps a press on the panel's own padding from reaching the catcher and closing the list.
---@realm client
function LIST.SwallowPress()
end

function LIST:OnMousePressed()
    self:Close()
end

function LIST:OnMouseWheeled()
    self:Close()

    return true
end

function LIST:OnKeyCodePressed(code)
    if ( code != KEY_ESCAPE ) then return end

    self:Close()

    return true
end

function LIST:Think()
    if ( !self.bClosing and ( !IsValid(self.owner) or kit.TakeEscape() ) ) then
        self:Close()
    end

    self.openFrac = kit.Damp(self.openFrac, self.bClosing and 0 or 1)

    if ( self.bClosing and self.openFrac <= 0.02 ) then
        self:Remove()
        return
    end

    local slide = ( 1 - kit.Ease(self.openFrac) ) * ScreenScale(2) * ( self.bAbove and 1 or -1 )
    self.panel:SetPos(self.anchorX, math.floor(self.anchorY + slide))
    self.panel:SetAlpha(255 * self.openFrac)
end

function LIST:Paint(width, height)
end

vgui.Register("marauth.kit.dropdown.list", LIST, "EditablePanel")
