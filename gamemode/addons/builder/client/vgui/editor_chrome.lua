--- The World Editor's dark Hammer design language: palette, bevels, glyph masks, motion helpers and the Derma skin every editor control paints through.
---@realm client

local BUILDER = marauth.builder
local EDITOR = BUILDER.editor

--- Removes editor windows nothing owns, such as one whose construction failed partway through a Lua refresh.
function EDITOR:RemoveOrphanFrames()
    for _, root in ipairs({ vgui.GetWorldPanel(), GetHUDPanel() }) do
        for _, panel in ipairs(root:GetChildren()) do
            if ( panel.ClassName == "marauth.builder.editor.workspace" and panel != self.frame ) then
                panel:Remove()
            end
        end
    end
end

--- Hides stale Derma instances before replacing editor controls during partial Lua refresh.
function EDITOR:PreparePanelReload()
    self:RemoveOrphanFrames()
    local frame = self.frame

    if ( !IsValid(frame) ) then
        return
    end

    frame:SetVisible(false)

    if ( isfunction(self.Close) ) then
        self:Close()
    else
        self.frame = nil
        self.viewports = nil
        frame.bClosing = true
        frame:Remove()
    end
end

EDITOR:PreparePanelReload()
EDITOR.panelUI = EDITOR.panelUI or {}

local ui = EDITOR.panelUI
local GLYPH_ROOT = "marauth/icons/editor/"
local TYPE_GLYPHS = {
    prop = "prop",
    npc = "npc",
    lootable = "lootable",
    spawn = "spawn",
    zone_box = "zone",
    zone_sphere = "sphere",
    zone_pvs = "radial",
    zone_trace = "radial",
    prefab = "prefab",
    entity = "entity",
}

ui.skinName = "MarauthWorldEditorDark"
ui.colors = {
    face = Color(46, 47, 50),
    faceHover = Color(60, 62, 66),
    faceDown = Color(33, 34, 36),
    dock = Color(39, 40, 42),
    well = Color(24, 25, 26),
    wellHover = Color(32, 33, 35),
    bevelLight = Color(74, 76, 80),
    bevelDark = Color(16, 16, 17),
    line = Color(62, 64, 67),
    selected = Color(38, 79, 138),
    selectedHover = Color(48, 96, 162),
    accent = Color(92, 156, 236),
    text = Color(224, 226, 228),
    muted = Color(150, 154, 158),
    disabled = Color(94, 97, 101),
    success = Color(104, 196, 122),
    warning = Color(236, 180, 84),
    failure = Color(232, 96, 88),
    tooltip = Color(20, 21, 22, 242),
    shadow = Color(0, 0, 0, 120),
}
ui.typeColors = {
    prop = Color(232, 214, 120),
    npc = Color(104, 220, 122),
    lootable = Color(232, 168, 84),
    spawn = Color(96, 216, 200),
    zone_box = Color(226, 72, 204),
    zone_sphere = Color(236, 132, 58),
    zone_pvs = Color(236, 132, 58),
    zone_trace = Color(236, 132, 58),
    prefab = Color(168, 188, 232),
    entity = Color(206, 212, 220),
}

marauth.fonts:Create("marauth.builder.editor.body", "DIN Pro Regular", 7)
marauth.fonts:Create("marauth.builder.editor.caption", "DIN Pro Regular", 6)
marauth.fonts:Create("marauth.builder.editor.heading", "DIN Pro Bold", 7.5)
marauth.fonts:Create("marauth.builder.editor.action", "DIN Pro Medium", 6.5)
marauth.fonts:Create("marauth.builder.editor.menu", "DIN Pro Regular", 6.5)
marauth.fonts:Create("marauth.builder.editor.key", "DIN Pro Medium", 5.5)
marauth.fonts:Create("marauth.builder.editor.ghost", "DIN Pro Light", 10)

marauth.option:Add("builder.editorAnimations", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.panel.menu.build_mode",
    name = "@builder.panel.option.editor_animations",
})

marauth.option:Add("builder.editorSounds", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.panel.menu.build_mode",
    name = "@builder.panel.option.editor_sounds",
})

--- Returns whether editor transitions should play rather than jump straight to their end state.
---@return boolean
function ui.HasMotion()
    return marauth.option:Get("builder.editorAnimations", true) != false
end

--- Eases `current` toward `target` at a rate that does not depend on the frame rate.
---@param current number
---@param target number
---@param speed number Higher settles faster; 14 lands in roughly a fifth of a second.
---@return number
function ui.Damp(current, target, speed)
    if ( !ui.HasMotion() ) then
        return target
    end

    if ( math.abs(current - target) < 0.001 ) then
        return target
    end

    return Lerp(1 - math.exp(-speed * RealFrameTime()), current, target)
end

--- Returns how far a timed transition has run, from 0 to 1.
---@param startedAt? number `RealTime` the transition began.
---@param duration number
---@return number
function ui.Progress(startedAt, duration)
    if ( !startedAt or !ui.HasMotion() ) then
        return 1
    end

    return math.Clamp((RealTime() - startedAt) / duration, 0, 1)
end

--- Smootherstep, the curve for movement that both starts and stops gently.
---@param fraction number
---@return number
function ui.Ease(fraction)
    return fraction * fraction * fraction * (fraction * (fraction * 6 - 15) + 10)
end

--- Cubic ease-out, the curve for things arriving on screen.
---@param fraction number
---@return number
function ui.EaseOut(fraction)
    local inverse = 1 - fraction
    return 1 - inverse * inverse * inverse
end

--- Blends two colours into a shared result table, which saves an allocation in paint code that runs every frame.
---@param from Color
---@param to Color
---@param fraction number
---@param result? table
---@return table
function ui.Mix(from, to, fraction, result)
    result = result or {}
    result.r = from.r + (to.r - from.r) * fraction
    result.g = from.g + (to.g - from.g) * fraction
    result.b = from.b + (to.b - from.b) * fraction
    result.a = (from.a or 255) + ((to.a or 255) - (from.a or 255)) * fraction

    return result
end

--- Plays a quiet interface cue unless the builder has turned them off.
---@param sound string
function ui.Cue(sound)
    if ( sound and marauth.option:Get("builder.editorSounds", true) != false ) then
        surface.PlaySound(sound)
    end
end

--- Fills a rectangle without the cost of a rounded shader, which every flat Hammer surface can do without.
---@param x number
---@param y number
---@param w number
---@param h number
---@param color Color
function ui.Rect(x, y, w, h, color)
    marauth.render().Rect(x, y, w, h):Color(color.r, color.g, color.b, color.a or 255):Draw()
end

--- Draws the raised Win32 bevel Hammer's chrome is built from.
---@param x number
---@param y number
---@param w number
---@param h number
---@param face? Color
function ui.Raised(x, y, w, h, face)
    ui.Rect(x, y, w, h, face or ui.colors.face)
    ui.Rect(x, y, w, 1, ui.colors.bevelLight)
    ui.Rect(x, y, 1, h, ui.colors.bevelLight)
    ui.Rect(x, y + h - 1, w, 1, ui.colors.bevelDark)
    ui.Rect(x + w - 1, y, 1, h, ui.colors.bevelDark)
end

--- Draws the sunken bevel of a pressed button, a field or a status pane.
---@param x number
---@param y number
---@param w number
---@param h number
---@param face? Color
function ui.Sunken(x, y, w, h, face)
    ui.Rect(x, y, w, h, face or ui.colors.well)
    ui.Rect(x, y, w, 1, ui.colors.bevelDark)
    ui.Rect(x, y, 1, h, ui.colors.bevelDark)
    ui.Rect(x, y + h - 1, w, 1, ui.colors.bevelLight)
    ui.Rect(x + w - 1, y, 1, h, ui.colors.bevelLight)
end

--- Draws the two-pixel etched rule that separates toolbar groups.
---@param x number
---@param y number
---@param length number
---@param bHorizontal? boolean
function ui.Etch(x, y, length, bHorizontal)
    if ( bHorizontal ) then
        ui.Rect(x, y, length, 1, ui.colors.bevelDark)
        ui.Rect(x, y + 1, length, 1, ui.colors.bevelLight)
    else
        ui.Rect(x, y, 1, length, ui.colors.bevelDark)
        ui.Rect(x + 1, y, 1, length, ui.colors.bevelLight)
    end
end

--- Draws the dotted handle at the start of a toolbar.
---@param x number
---@param y number
---@param h number
function ui.Gripper(x, y, h)
    local step = math.max(3, ScreenScale(1))

    for offset = 0, h - 2, step do
        ui.Rect(x, y + offset, 2, 2, ui.colors.bevelLight)
        ui.Rect(x + 1, y + offset + 1, 1, 1, ui.colors.bevelDark)
    end
end

--- Draws one edge of a dashed rectangle, visiting only the dashes that fall inside the visible span so an edge far longer than the screen costs no more than a short one.
---@param x number Left of the edge.
---@param y number Top of the edge.
---@param length number
---@param bVertical boolean
---@param bReversed boolean Whether the dashes run from the far end of the edge.
---@param low number Start of the visible span, measured along the edge in the direction the dashes run.
---@param high number End of the visible span.
---@param dash number
---@param offset number Dash offset in pixels, below one period.
---@param color Color
local function DrawDashedEdge(x, y, length, bVertical, bReversed, low, high, dash, offset, color)
    local period = dash * 2
    local start = offset - period

    if ( low > start ) then
        start = start + math.floor((low - start) / period) * period
    end

    for position = start, math.min(length, high), period do
        local first = math.max(position, 0)
        local size = math.min(position + dash, length) - first

        if ( size <= 0 ) then
            continue
        end

        local along = bReversed and length - first - size or first

        if ( bVertical ) then
            ui.Rect(x, y + along, 1, size, color)
        else
            ui.Rect(x + along, y, size, 1, color)
        end
    end
end

--- Draws a rectangle of dashes whose phase can run, which gives selection the marching-ants look. Given the size of the area being painted, it skips every dash outside it, which keeps a rectangle that projects far past the screen from costing a frame.
---@param x number
---@param y number
---@param w number
---@param h number
---@param color Color
---@param phase? number Dash offset in pixels.
---@param clipW? number Width of the painted area, whose origin the rectangle is measured from.
---@param clipH? number Height of the painted area.
function ui.DashedRect(x, y, w, h, color, phase, clipW, clipH)
    if ( !(w >= 0 and h >= 0 and w < math.huge and h < math.huge) or x != x or y != y ) then
        return
    end

    local dash = math.max(3, ScreenScale(1.2))
    local offset = (phase or 0) % (dash * 2)
    local right, bottom = x + w, y + h
    local bClipped = clipW != nil and clipH != nil
    local bTop = !bClipped or (y >= -1 and y <= clipH)
    local bBottom = !bClipped or (bottom >= 0 and bottom <= clipH + 1)
    local bLeft = !bClipped or (x >= -1 and x <= clipW)
    local bRight = !bClipped or (right >= 0 and right <= clipW + 1)

    if ( bTop ) then
        DrawDashedEdge(x, y, w, false, false, bClipped and -x or 0, bClipped and clipW - x or w, dash, offset, color)
    end

    if ( bBottom ) then
        DrawDashedEdge(x, bottom - 1, w, false, true, bClipped and right - clipW or 0, bClipped and right or w, dash, offset, color)
    end

    if ( bLeft ) then
        DrawDashedEdge(x, y, h, true, true, bClipped and bottom - clipH or 0, bClipped and bottom or h, dash, offset, color)
    end

    if ( bRight ) then
        DrawDashedEdge(right - 1, y, h, true, false, bClipped and -y or 0, bClipped and clipH - y or h, dash, offset, color)
    end
end

local glyphs = {}

--- Resolves a glyph mask once, answering false when the art has not reached this client yet.
---@param name string
---@return IMaterial|boolean
function ui.GetGlyph(name)
    local glyph = glyphs[name]

    if ( glyph == nil ) then
        local material = Material(GLYPH_ROOT .. name .. ".png", "smooth mips")
        glyph = !material:IsError() and material or false
        glyphs[name] = glyph
    end

    return glyph
end

--- Draws a tinted glyph centred on a point, degrading to its first two letters on a client that is still missing the art.
---@param name string
---@param x number
---@param y number
---@param size number
---@param color Color
---@param rotation? number Degrees, for chevrons and spinners.
function ui.DrawGlyph(name, x, y, size, color, rotation)
    local glyph = ui.GetGlyph(name)

    if ( !glyph ) then
        draw.SimpleText(string.upper(string.sub(name, 1, 2)), "marauth.builder.editor.key", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    surface.SetMaterial(glyph)
    surface.SetDrawColor(color.r, color.g, color.b, color.a or 255)

    if ( rotation ) then
        surface.DrawTexturedRectRotated(x, y, size, size, rotation)
    else
        surface.DrawTexturedRect(math.floor(x - size / 2), math.floor(y - size / 2), size, size)
    end
end

--- Reduces an authored record to the id its colour and glyph are keyed by.
---@param record table
---@return string
function ui.GetRecordType(record)
    local typeID = record.editorType or record.kind or record.type or "entity"

    if ( record.collection == "zones" ) then
        typeID = "zone_" .. tostring(record.type)
    elseif ( record.class == "prop_physics" or record.class == "prop_dynamic" ) then
        typeID = "prop"
    end

    return ui.typeColors[typeID] and typeID or "entity"
end

--- Returns the glyph and tint that identify an authored record or catalogue entry across the editor.
---@param record table
---@return string glyph
---@return Color color
function ui.GetRecordGlyph(record)
    local typeID = ui.GetRecordType(record)
    return TYPE_GLYPHS[typeID] or "entity", ui.typeColors[typeID]
end

--- Draws a labelled keycap for shortcut lists and returns its width.
---@param text string
---@param x number
---@param y number
---@return number wide
---@return number tall
function ui.DrawKey(text, x, y)
    surface.SetFont("marauth.builder.editor.key")
    local textWide, textTall = surface.GetTextSize(text)
    local pad = ScreenScale(1.5)
    local wide = textWide + pad * 2
    local tall = textTall + ScreenScale(0.5)
    ui.Raised(x, y, wide, tall, ui.colors.faceHover)
    draw.SimpleText(text, "marauth.builder.editor.key", x + wide / 2, y + tall / 2, ui.colors.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    return wide, tall
end

local SKIN = {
    PrintName = "Marauth World Editor Dark",
    Author = "Marauth",
    DermaVersion = 1,
    Colours = table.Copy(derma.GetNamedSkin("Default").Colours),
    colTextEntryText = ui.colors.text,
    colTextEntryTextCursor = ui.colors.text,
    colTextEntryTextHighlight = ui.colors.selected,
    colTextEntryTextPlaceholder = ui.colors.muted,
}

SKIN.Colours.Label.Default = ui.colors.text
SKIN.Colours.Label.Dark = ui.colors.text
SKIN.Colours.Label.Bright = ui.colors.text
SKIN.Colours.Label.Highlight = ui.colors.accent
SKIN.Colours.Button.Normal = ui.colors.text
SKIN.Colours.Button.Hover = ui.colors.text
SKIN.Colours.Button.Down = ui.colors.text
SKIN.Colours.Button.Disabled = ui.colors.disabled
SKIN.Colours.Window.TitleActive = ui.colors.text
SKIN.Colours.Window.TitleInactive = ui.colors.muted

function SKIN:PaintFrame(_, w, h)
    ui.Raised(0, 0, w, h, ui.colors.face)
end

function SKIN:PaintPanel(panel, w, h)
    if ( panel.m_bBackground ) then
        ui.Rect(0, 0, w, h, ui.colors.dock)
    end
end

local buttonFace = {}

function SKIN:PaintButton(panel, w, h)
    if ( !panel.m_bBackground ) then
        return
    end

    local bSelected = panel.m_bSelected or panel.m_bToggle
    panel.editorHoverFraction = ui.Damp(panel.editorHoverFraction or 0, panel.Hovered and panel:IsEnabled() and 1 or 0, 16)

    if ( !panel:IsEnabled() ) then
        ui.Rect(0, 0, w, h, ui.colors.dock)
        marauth.render().Rect(0, 0, w, h):Outline(1):Color(ui.colors.line.r, ui.colors.line.g, ui.colors.line.b, 255):Draw()
    elseif ( panel.Depressed or bSelected ) then
        ui.Sunken(0, 0, w, h, bSelected and ui.colors.selected or ui.colors.faceDown)
    else
        ui.Raised(0, 0, w, h, ui.Mix(ui.colors.face, ui.colors.faceHover, panel.editorHoverFraction, buttonFace))
    end
end

function SKIN:PaintTextEntry(panel, w, h)
    if ( panel.m_bBackground ) then
        ui.Sunken(0, 0, w, h, panel:IsEnabled() and ui.colors.well or ui.colors.dock)

        if ( panel:HasFocus() ) then
            marauth.render().Rect(0, 0, w, h):Outline(1):Color(ui.colors.accent.r, ui.colors.accent.g, ui.colors.accent.b, 255):Draw()
        end
    end

    local textColor = panel:IsEnabled() and panel:GetTextColor() or ui.colors.disabled
    panel:DrawTextEntryText(textColor, panel:GetHighlightColor(), panel:GetCursorColor())

    if ( panel:GetText() == "" and !panel:HasFocus() and panel:GetPlaceholderText() ) then
        draw.SimpleText(panel:GetPlaceholderText(), panel:GetFont(), ScreenScale(2), h / 2, panel:GetPlaceholderColor(), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

function SKIN:PaintMenu(_, w, h)
    ui.Raised(0, 0, w, h, ui.colors.face)
end

function SKIN:PaintMenuOption(panel, w, h)
    if ( panel.Hovered or panel.Highlight ) then
        ui.Rect(1, 0, w - 2, h, ui.colors.selected)
    end
end

function SKIN:PaintMenuSpacer(_, w, h)
    ui.Etch(ScreenScale(2), math.floor(h / 2) - 1, w - ScreenScale(4), true)
end

function SKIN:PaintMenuRightArrow(_, w, h)
    ui.DrawGlyph("chevron", w / 2, h / 2, h * 0.7, ui.colors.muted)
end

function SKIN:PaintComboBox(panel, w, h)
    local bActive = panel.Depressed or panel:IsMenuOpen()
    ui.Sunken(0, 0, w, h, (bActive or panel.Hovered) and ui.colors.wellHover or ui.colors.well)
end

function SKIN:PaintComboDownArrow(panel, w, h)
    ui.DrawGlyph("caret", w / 2, h / 2, math.min(w, h) * 0.8, panel.ComboBox:IsEnabled() and ui.colors.muted or ui.colors.disabled)
end

function SKIN:PaintVScrollBar(_, w, h)
    ui.Rect(0, 0, w, h, ui.colors.well)
end

SKIN.PaintHScrollBar = SKIN.PaintVScrollBar

local gripFace = {}

function SKIN:PaintScrollBarGrip(panel, w, h)
    panel.editorHoverFraction = ui.Damp(panel.editorHoverFraction or 0, (panel.Hovered or panel.Depressed) and 1 or 0, 16)
    ui.Raised(0, 0, w, h, ui.Mix(ui.colors.face, ui.colors.faceHover, panel.editorHoverFraction, gripFace))
end

function SKIN:PaintButtonUp(panel, w, h)
    self:PaintButton(panel, w, h)
    ui.DrawGlyph("caret", w / 2, h / 2, w * 0.8, ui.colors.muted, 180)
end

function SKIN:PaintButtonDown(panel, w, h)
    self:PaintButton(panel, w, h)
    ui.DrawGlyph("caret", w / 2, h / 2, w * 0.8, ui.colors.muted)
end

function SKIN:PaintWindowCloseButton(panel, w, h)
    self:PaintButton(panel, w, h)
    ui.DrawGlyph("cancel", w / 2, h / 2, h * 0.55, ui.colors.text)
end

derma.DefineSkin(ui.skinName, "Dark Hammer controls for the World Editor", SKIN)
