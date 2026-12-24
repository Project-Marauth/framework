--- Shared UI kit for the group panels: painters + builders so every panel shares one dark, moody, modern look (flat near-black cards, hairline edges, restrained white text, and the framework's `marauth.button.general` for actions). Lives in `libraries/` so it loads before the `interface/` panels on every full addon include and stays resident through single-file hot reloads. Keep new group UI on these instead of raw Derma styling.
---@realm client

-- Defensive: this file can load before `sh_groups.lua` depending on directory order, so make sure the namespace exists.
marauth.groups = marauth.groups or {}
marauth.groups.ui = marauth.groups.ui or {}

local ui = marauth.groups.ui

--- Draws a one-pixel separator along the bottom edge. Panels stay background-less; hairlines carry the structure instead.
---@realm client
---@param w number
---@param h number
---@param color? Color Defaults to a faint white.
function ui.HairlineBottom(w, h, color)
    marauth.render.Draw(0, 0, h - 1, w, 1, color or MARAUTH_COLOR_WHITE_05)
end

--- Draws a hairline frame around a region. The mono treatment carries structure with outlines instead of fills.
---@realm client
---@param w number
---@param h number
---@param color? Color Defaults to a faint white.
function ui.Frame(w, h, color)
    marauth.render.DrawOutlined(0, 0, 0, w, h, color or MARAUTH_COLOR_WHITE_10, 1)
end

--- Uppercases and letterspaces text with the framework's shared treatment.
---@realm client
---@param text string
---@return string spaced
function ui.Spaced(text)
    return marauth.typography.LetterSpace(text)
end

--- Docks a numbered mono section header (ghost numeral, letterspaced title, hairline rule) and stamps it into the reveal cascade.
---@realm client
---@param parent Panel
---@param index number 1-based section index, rendered as the ghost numeral.
---@param title string
---@return Panel
function ui.Section(parent, index, title)
    local section = parent:Add("marauth.groups.section")
    section:Dock(TOP)
    section:DockMargin(0, ScreenScale(index > 1 and 8 or 4), 0, ScreenScale(3))
    section:SetInfo(title, index)
    marauth.typography.SetRevealIndex(section, index)

    return section
end

--- Docks a body label (single line by default).
---@realm client
---@param parent Panel
---@param text string
---@param color? Color
---@return Panel
function ui.Body(parent, text, color)
    local label = parent:Add("DLabel")
    label:Dock(TOP)
    label:SetFont("marauth.groups.body")
    label:SetTextColor(color or MARAUTH_COLOR_WHITE_60)
    label:SetText(text)
    label:SizeToContentsY()

    return label
end

--- Styles a DTextEntry as a minimal underline field (no box): light text over the menu chrome with a hairline that brightens on focus.
---@realm client
---@param entry Panel A DTextEntry.
---@return Panel
function ui.StyleEntry(entry)
    entry:SetFont("marauth.groups.body")
    entry:SetTextColor(MARAUTH_COLOR_WHITE)
    entry:SetCursorColor(MARAUTH_COLOR_WHITE)
    entry:SetPaintBackground(false)

    entry.Paint = function(this, w, h)
        this:DrawTextEntryText(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_INFO, MARAUTH_COLOR_WHITE)
        ui.HairlineBottom(w, h, this:HasFocus() and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_10)
    end

    return entry
end

-- ---------------------------------------------------------------------------
-- Cinematic-mono components: section header, boxed-invert action, choice tile,
-- emblem cell, inline row action, list row, and the modal chrome every group
-- dialog is built on.
-- ---------------------------------------------------------------------------

---@class marauth.groups.section : DPanel
--- Numbered section header: an oversized ghost numeral, a letterspaced title, and a hairline rule running out to the right edge.
local SECTION = {}

function SECTION:Init()
    self:SetTall(ScreenScale(12))
    self:SetMouseInputEnabled(false)
end

--- Binds the header to a section title and its 1-based index (rendered as the ghost "01" numeral).
---@realm client
---@param title string
---@param index number
function SECTION:SetInfo(title, index)
    self.spacedTitle = ui.Spaced(title)
    self.numberText = string.format("%02d", index)
end

function SECTION:Paint(w, h)
    if ( !isstring(self.spacedTitle) ) then return end

    local a = marauth.typography.GetRevealFrac(self)
    if ( a <= 0 ) then return end

    local centerY = h / 2 + (1 - a) * ScreenScale(2)

    surface.SetFont("marauth.groups.ghost")
    local ghostWidth = surface.GetTextSize(self.numberText)
    draw.SimpleText(self.numberText, "marauth.groups.ghost", 0, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, 18 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local x = ghostWidth + ScreenScale(4)
    surface.SetFont("marauth.groups.section")
    local titleWidth = surface.GetTextSize(self.spacedTitle)
    draw.SimpleText(self.spacedTitle, "marauth.groups.section", x, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, 160 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local ruleStart = x + titleWidth + ScreenScale(5)
    if ( w > ruleStart ) then
        marauth.render.Draw(0, ruleStart, centerY, w - ruleStart, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 * a))
    end
end

vgui.Register("marauth.groups.section", SECTION, "DPanel")

---@class marauth.groups.action : marauth.button.base
--- Boxed-invert action button: outlined at rest, filling toward its accent on hover with the label inverting to black. Locking it dims the box and swallows the click.
local ACTION = {}

AccessorFunc(ACTION, "bLocked", "Locked", FORCE_BOOL)

function ACTION:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Sets the label (letterspaced on assignment) and the fill accent.
---@realm client
---@param text string
---@param accent? Color Defaults to white.
function ACTION:SetAction(text, accent)
    self.spacedLabel = ui.Spaced(text)
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
end

--- Sets the callback fired on click while the button is unlocked.
---@realm client
---@param callback function
function ACTION:SetCallback(callback)
    self.callback = callback
end

function ACTION:DoClick()
    if ( self:GetLocked() ) then return end
    if ( !isfunction(self.callback) ) then return end

    self.callback()
end

function ACTION:Paint(w, h)
    local bLocked = self:GetLocked()
    local frac = bLocked and 0 or self:UpdateHoverFrac()
    local accent = self.accent or MARAUTH_COLOR_WHITE

    local fill = Lerp(frac, 0, 220)
    if ( fill > 0 ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(accent, fill))
    end

    ui.Frame(w, h, ColorAlpha(accent, bLocked and 30 or Lerp(frac, 90, 220)))

    if ( !isstring(self.spacedLabel) ) then return end

    local textColor = fill > 110 and MARAUTH_COLOR_BLACK or ColorAlpha(accent, bLocked and 60 or 255)
    draw.SimpleText(self.spacedLabel, "marauth.groups.section", w / 2, h / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.groups.action", ACTION, "marauth.button.base")

---@class marauth.groups.choice : marauth.button.base
--- Selectable tile for an option row (alignments): hairline box that fills toward its accent on hover and stays inverted while selected.
local CHOICE = {}

function CHOICE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Binds the tile to a label and its accent color.
---@realm client
---@param text string
---@param accent Color
function CHOICE:SetChoice(text, accent)
    self.spacedLabel = ui.Spaced(text)
    self:SetAccent(accent)
end

--- Updates the choice color without rebuilding its letterspaced label.
---@realm client
---@param accent Color
function CHOICE:SetAccent(accent)
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
end

function CHOICE:Paint(w, h)
    local frac = self:UpdateHoverFrac()
    local bSelected = self:GetSelected()
    local accent = self.accent or MARAUTH_COLOR_WHITE

    local fill = bSelected and 225 or Lerp(frac, 0, 45)
    if ( fill > 0 ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(accent, fill))
    end

    ui.Frame(w, h, ColorAlpha(accent, bSelected and 255 or Lerp(frac, 60, 170)))

    if ( !isstring(self.spacedLabel) ) then return end

    draw.SimpleText(self.spacedLabel, "marauth.groups.section", w / 2, h / 2, bSelected and MARAUTH_COLOR_BLACK or ColorAlpha(accent, Lerp(frac, 190, 255)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.groups.choice", CHOICE, "marauth.button.base")

---@class marauth.groups.cell : marauth.button.base
--- Emblem cell for the picker grid: a hairline square that washes on hover and inverts to the group's accent once picked, tinting the emblem with it.
local CELL = {}

function CELL:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Sets the emblem material or path, resolving paths only when the cell is painted.
---@realm client
---@param material IMaterial|string
function CELL:SetEmblem(material)
    self.emblemMaterial = material
end

--- Sets the logo scale within the padded cell face.
---@realm client
---@param scale number
function CELL:SetEmblemScale(scale)
    self.emblemScale = math.Clamp(tonumber(scale) or 1, 0.1, 1)
end

--- Sets the accent used for the selected state (the live group color).
---@realm client
---@param accent Color
function CELL:SetAccent(accent)
    self.accent = accent
end

--- Displays a solid color swatch using the emblem cell's hover and selection frame.
---@realm client
---@param color Color
function CELL:SetSwatch(color)
    self.swatchColor = color
    self:SetAccent(color)
end

function CELL:Paint(w, h)
    local frac = self:UpdateHoverFrac()
    local bSelected = self:GetSelected()
    local accent = IsColor(self.accent) and self.accent or MARAUTH_COLOR_WHITE

    if ( bSelected ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(accent, 40))
    elseif ( frac > 0 ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(MARAUTH_COLOR_WHITE, 16 * frac))
    end

    ui.Frame(w, h, bSelected and accent or ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 18, 60)))

    if ( IsColor(self.swatchColor) ) then
        local inset = ScreenScale(3)
        marauth.render.Draw(0, inset, inset, w - inset * 2, h - inset * 2, self.swatchColor)

        if ( bSelected ) then
            draw.SimpleText("+", "marauth.groups.section", w / 2, h / 2, MARAUTH_COLOR_BLACK, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end

        return
    end

    if ( !self.emblemMaterial ) then return end

    local material = marauth.groups:Material(self.emblemMaterial, true)
    if ( !material ) then return end

    local inset = ScreenScale(3)
    local tint = bSelected and accent or ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 150, 235))
    local size = math.max(0, math.min(w, h) - inset * 2) * ( self.emblemScale or 1 )
    marauth.render.DrawMaterial(0, (w - size) / 2, (h - size) / 2, size, size, tint, material)
end

vgui.Register("marauth.groups.cell", CELL, "marauth.button.base")

---@class marauth.groups.inline : marauth.button.base
--- Text-only inline action for list rows (edit / kick / revoke): letterspaced micro label that lifts to its accent on hover, no box until hovered.
local INLINE = {}

function INLINE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Binds the action's label and accent.
---@realm client
---@param text string
---@param accent? Color Defaults to white.
function INLINE:SetAction(text, accent)
    self.spacedLabel = ui.Spaced(text)
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
end

--- Sets the callback fired on click.
---@realm client
---@param callback function
function INLINE:SetCallback(callback)
    self.callback = callback
end

function INLINE:DoClick()
    if ( !isfunction(self.callback) ) then return end

    self.callback()
end

function INLINE:Paint(w, h)
    local frac = self:UpdateHoverFrac()
    local accent = self.accent or MARAUTH_COLOR_WHITE

    if ( frac > 0 ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(accent, 22 * frac))
        ui.Frame(w, h, ColorAlpha(accent, 120 * frac))
    end

    if ( !isstring(self.spacedLabel) ) then return end

    draw.SimpleText(self.spacedLabel, "marauth.groups.meta", w / 2, h / 2, ColorAlpha(accent, Lerp(frac, 110, 255)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.groups.inline", INLINE, "marauth.button.base")

---@class marauth.groups.row : DPanel
--- One list row (roster member, pending invite, rank): hairline bottom, faint hover wash, a primary and a secondary label, and room on the right for docked inline actions. Rows are inert panels rather than buttons because their actions are the interactive parts.
local ROW = {}

function ROW:Init()
    self:SetTall(ScreenScale(15))
    self.hoverFrac = 0
    self.inset = ScreenScale(2)
end

--- Sets how far in from the left the labels start, so a row carrying a docked avatar or icon does not paint text over it.
---@realm client
---@param inset number
function ROW:SetInset(inset)
    self.inset = inset
end

--- Binds the row's two labels and the tint of the primary one.
---@realm client
---@param primary string Left-hand label.
---@param secondary? string Second line under the primary, drawn in the meta face.
---@param accent? Color Primary label color. Defaults to white.
function ROW:SetInfo(primary, secondary, accent)
    self.primary = primary
    self.secondary = secondary
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
end

function ROW:Paint(w, h)
    self.hoverFrac = math.Approach(self.hoverFrac, self:IsHovered() and 1 or 0, FrameTime() * 8)

    if ( self.hoverFrac > 0 ) then
        marauth.render.Draw(0, 0, 0, w, h, ColorAlpha(MARAUTH_COLOR_WHITE, 10 * self.hoverFrac))
    end

    ui.HairlineBottom(w, h)

    if ( !isstring(self.primary) ) then return end

    local bSubLine = isstring(self.secondary) and self.secondary != ""
    draw.SimpleText(self.primary, "marauth.groups.body", self.inset, h * (bSubLine and 0.34 or 0.5), self.accent or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( !bSubLine ) then return end

    draw.SimpleText(self.secondary, "marauth.groups.meta", self.inset, h * 0.72, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.groups.row", ROW, "DPanel")

---@class marauth.groups.modal : DFrame
--- Borderless popup carrying the mono chrome: near-black rounded fill, hairline outline, letterspaced heading over a rule, and a boxed-invert close in the corner. Every group dialog (confirm, rank editor, invite picker, invite popup) is built on this instead of hand-rolling frame paint.
local MODAL = {}

function MODAL:Init()
    if ( IsValid(self.lblTitle) ) then self:SetTitle("") end
    if ( IsValid(self.btnClose) ) then self:ShowCloseButton(false) end

    self:SetDraggable(false)
    self:SetSizable(false)
    self:SetDeleteOnClose(true)
    self:DockPadding(ScreenScale(8), ScreenScale(18), ScreenScale(8), ScreenScale(8))
    self:MakePopup()

    self.closeButton = vgui.Create("marauth.groups.action", self)
    self.closeButton:SetSize(ScreenScale(24), ScreenScale(9))
    self.closeButton:SetAction(marauth.language:Get("groups.ui.close"), MARAUTH_COLOR_WHITE)

    self.closeButton:SetCallback(function()
        self:Close()
    end)

    self.closeButton:SetZPos(100)
end

--- Sets the heading (letterspaced on assignment).
---@realm client
---@param text string
function MODAL:SetHeading(text)
    self.heading = ui.Spaced(text)
end

function MODAL:PerformLayout(w, h)
    if ( IsValid(self.closeButton) ) then
        self.closeButton:SetPos(w - ScreenScale(8) - self.closeButton:GetWide(), ScreenScale(5))
    end
end

function MODAL:Paint(w, h)
    marauth.render.Draw(6, 0, 0, w, h, MARAUTH_COLOR_BLACK_90)
    marauth.render.DrawOutlined(6, 0, 0, w, h, MARAUTH_COLOR_WHITE_10, 1)

    if ( isstring(self.heading) ) then
        draw.SimpleText(self.heading, "marauth.groups.section", ScreenScale(8), ScreenScale(9), MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    marauth.render.Draw(0, ScreenScale(8), ScreenScale(14), w - ScreenScale(16), 1, MARAUTH_COLOR_WHITE_05)
end

vgui.Register("marauth.groups.modal", MODAL, "DFrame")

-- ---------------------------------------------------------------------------
-- Builders composed from the components above
-- ---------------------------------------------------------------------------

--- Creates and centers a mono modal.
---@realm client
---@param title string Heading text.
---@param wide number
---@param tall number
---@return Panel
function ui.Modal(title, wide, tall)
    local modal = vgui.Create("marauth.groups.modal")
    modal:SetSize(wide, tall)
    modal:SetHeading(title)
    modal:Center()

    return modal
end

--- Raises a two-button confirmation modal. Nothing happens unless the user picks the confirm action.
---@realm client
---@param title string Heading text.
---@param body string Body copy.
---@param confirmText string Label for the confirming action.
---@param accent? Color Accent for the confirming action. Defaults to the error red.
---@param onConfirm function Runs after the modal closes.
---@return Panel
function ui.Confirm(title, body, confirmText, accent, onConfirm)
    local modal = ui.Modal(title, ScreenScale(150), ScreenScale(70))

    local text = modal:Add("DLabel")
    text:Dock(TOP)
    text:SetFont("marauth.groups.body")
    text:SetTextColor(MARAUTH_COLOR_WHITE_70)
    text:SetWrap(true)
    text:SetAutoStretchVertical(true)
    text:SetText(body)

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(15))

    local cancel = row:Add("marauth.groups.action")
    cancel:Dock(LEFT)
    cancel:DockMargin(0, 0, ScreenScale(3), 0)
    cancel:SetAction(marauth.language:Get("groups.ui.cancel"), MARAUTH_COLOR_WHITE)

    cancel:SetCallback(function()
        modal:Close()
    end)

    local confirm = row:Add("marauth.groups.action")
    confirm:Dock(FILL)
    confirm:SetAction(confirmText, accent or MARAUTH_COLOR_ERROR)

    confirm:SetCallback(function()
        modal:Close()
        if ( isfunction(onConfirm) ) then onConfirm() end
    end)

    row.PerformLayout = function(_, w)
        cancel:SetWide(w * 0.35)
    end

    return modal
end

--- Docks the emblem picker: a framed grid of hairline cells that tints to the caller's accent once picked. The grid shows every emblem at once, deriving the frame height from the wrap rather than scrolling inside itself.
---@realm client
---@param parent Panel
---@param opts table { getSelected = function -> string, setSelected = function(id), getAccent = function -> Color }.
---@return Panel frame
function ui.EmblemGrid(parent, opts)
    local cellSize = ScreenScale(16)
    local space = ScreenScale(2)
    local inset = ScreenScale(3)

    local frame = parent:Add("DPanel")
    frame:Dock(TOP)

    frame.Paint = function(_, w, h)
        ui.Frame(w, h)
    end

    frame.PerformLayout = function(this, w)
        local columns = math.max(1, math.floor((w - inset * 2 + space) / (cellSize + space)))
        local rows = math.ceil(#MARAUTH_CONFIG_GROUP_EMBLEMS / columns)
        local tall = rows * (cellSize + space) - space + inset * 2

        if ( this:GetTall() != tall ) then
            this:SetTall(tall)
        end
    end

    local grid = frame:Add("DIconLayout")
    grid:Dock(TOP)
    grid:DockMargin(inset, inset, inset, inset)
    grid:SetSpaceX(space)
    grid:SetSpaceY(space)

    for i = 1, #MARAUTH_CONFIG_GROUP_EMBLEMS do
        local emblem = MARAUTH_CONFIG_GROUP_EMBLEMS[i]

        local cell = grid:Add("marauth.groups.cell")
        cell:SetSize(cellSize, cellSize)
        cell:SetEmblem(emblem.material)
        cell:SetTooltip(marauth.language:Translate(emblem.name))

        cell.Think = function(this)
            this:SetSelected(opts.getSelected() == emblem.id)
            this:SetAccent(opts.getAccent())
        end

        cell.DoClick = function()
            opts.setSelected(emblem.id)
        end
    end

    return frame
end

--- Docks named color presets and a framed custom mixer with a swatch and channel readout.
---@realm client
---@param parent Panel
---@param color Color Starting color.
---@param onChange function function(Color) called on every change.
---@return Panel frame
function ui.ColorField(parent, color, onChange)
    local current = Color(color.r, color.g, color.b)

    local presets = parent:Add("DIconLayout")
    presets:Dock(TOP)
    presets:DockMargin(0, 0, 0, ScreenScale(3))
    presets:SetSpaceX(ScreenScale(2))
    presets:SetSpaceY(ScreenScale(2))

    local frame = parent:Add("DPanel")
    frame:Dock(TOP)
    frame:SetTall(ScreenScale(48))
    frame:DockPadding(ScreenScale(3), ScreenScale(3), ScreenScale(3), ScreenScale(3))

    frame.Paint = function(_, w, h)
        ui.Frame(w, h)
    end

    local mixer = frame:Add("DColorMixer")
    mixer:Dock(FILL)
    mixer:SetPaintBackground(false)
    mixer:SetPalette(false)
    mixer:SetAlphaBar(false)
    mixer:SetWangs(false)
    mixer:SetColor(current)

    mixer.ValueChanged = function(_, picked)
        current = Color(picked.r, picked.g, picked.b)
        if ( isfunction(onChange) ) then onChange(current) end
    end

    for _, preset in ipairs(MARAUTH_CONFIG_GROUP_COLOR_PRESETS) do
        local cell = presets:Add("marauth.groups.cell")
        cell:SetSize(ScreenScale(16), ScreenScale(16))
        cell:SetSwatch(preset.color)
        cell:SetTooltip(marauth.language:Translate(preset.name))

        cell.Think = function(this)
            this:SetSelected(current.r == preset.color.r and current.g == preset.color.g and current.b == preset.color.b)
        end

        cell.DoClick = function()
            mixer:SetColor(preset.color)
        end
    end

    local readout = parent:Add("DPanel")
    readout:Dock(TOP)
    readout:DockMargin(0, ScreenScale(3), 0, ScreenScale(4))
    readout:SetTall(ScreenScale(9))
    readout:SetMouseInputEnabled(false)

    readout.Paint = function(_, w, h)
        local swatch = ScreenScale(9)

        marauth.render.Draw(0, 0, (h - swatch) / 2, swatch, swatch, current)

        draw.SimpleText(marauth.language:Get("groups.color.readout", string.format("%03d", current.r), string.format("%03d", current.g), string.format("%03d", current.b)), "marauth.groups.meta", swatch + ScreenScale(4), h / 2, MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(string.upper(string.format("#%02x%02x%02x", current.r, current.g, current.b)), "marauth.groups.meta", w, h / 2, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    return frame
end

--- Docks alignment icons using the emblem picker cells, with names available as tooltips.
---@realm client
---@param parent Panel
---@param entries table Array of { id, name, color, material?, iconScale? }.
---@param opts table { getSelected = function -> string, setSelected = function(id), wide?, tall? }.
---@return Panel row
function ui.ChoiceRow(parent, entries, opts)
    local wide = opts.wide or ScreenScale(24)
    local tall = opts.tall or wide

    local row = parent:Add("DIconLayout")
    row:Dock(TOP)
    row:SetTall(tall)
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))

    for i = 1, #entries do
        local entry = entries[i]

        local tile = row:Add("marauth.groups.cell")
        tile:SetSize(wide, tall)
        tile:SetEmblem(entry.material or "marauth/icons/groups/peace-dove.png")
        tile:SetEmblemScale(entry.iconScale or 1)
        tile:SetAccent(entry.color)
        tile:SetTooltip(marauth.language:Translate(entry.name))

        tile.Think = function(this)
            this:SetSelected(opts.getSelected() == entry.id)
        end

        tile.DoClick = function()
            opts.setSelected(entry.id)
        end
    end

    return row
end

--- Formats a unix timestamp as a coarse relative age ("just now", "12m ago", "3h ago", "2d ago").
---@realm client
---@param time number Unix timestamp.
---@return string
function ui.RelativeTime(time)
    local elapsed = os.time() - ( tonumber(time) or 0 )
    if ( elapsed < 60 ) then return marauth.language:Get("groups.time.justNow") end
    if ( elapsed < 3600 ) then return marauth.language:Get("groups.time.minutesAgo", math.floor(elapsed / 60)) end
    if ( elapsed < 86400 ) then return marauth.language:Get("groups.time.hoursAgo", math.floor(elapsed / 3600)) end

    return marauth.language:Get("groups.time.daysAgo", math.floor(elapsed / 86400))
end

--- Formats a countdown in seconds as a compact "4m 20s" / "45s" label.
---@realm client
---@param seconds number
---@return string
function ui.Countdown(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    if ( seconds < 60 ) then return marauth.language:Get("groups.time.seconds", seconds) end

    return marauth.language:Get("groups.time.minutesSeconds", math.floor(seconds / 60), seconds % 60)
end
