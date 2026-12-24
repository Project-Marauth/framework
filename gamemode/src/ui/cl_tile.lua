DEFINE_BASECLASS("marauth.button.base")

--- One selectable cell in a `marauth.tile.row` (`marauth.tile`), kept bare like the character menus: nothing behind the content at rest, a faint ground and hairline outline on hover, and a white bar along the bottom edge when selected. The cell itself is only the frame; what it shows is chosen by exactly one of `SetModelContent`, `SetSwatch`, `SetGlyph` or `SetIcon`, so a model preview, a flat colour, a glyph and an icon all read as members of the same row.
---@class marauth.tile : marauth.button.base
---@field model Panel|nil The docked `marauth.model` created by `SetModelContent`, when the tile is in model mode.
local PANEL = {}

AccessorFunc(PANEL, "vValue", "Value")
AccessorFunc(PANEL, "sCaption", "Caption", FORCE_STRING)

--- Initialises the tile with no label and a hand cursor.
---@realm client
function PANEL:Init()
    self:SetText("")
    self:SetCursor("hand")
end

--- Puts the tile into model mode, creating and returning the docked `marauth.model` the caller then dresses. Safe to call once per tile; a second call returns the panel already created.
---@realm client
---@return Panel model The docked model preview.
function PANEL:SetModelContent()
    if ( IsValid(self.model) ) then return self.model end

    local model = vgui.Create("marauth.model", self)
    model:Dock(FILL)
    model:DockMargin(ScreenScale(1), ScreenScale(1), ScreenScale(1), ScreenScale(1))
    model:SetMouseInputEnabled(false)

    self.model = model

    return model
end

--- Puts the tile into swatch mode, filling it with a flat colour. Used by the hair-colour palette, where a tinted head crop reads slower than the colour itself does.
---@realm client
---@param color Color The colour to fill with.
function PANEL:SetSwatch(color)
    self.swatch = color
end

--- Puts the tile into glyph mode, drawing a single character centred in the cell. Used by the gender and eyesight toggles, where the choice has no model to preview.
---@realm client
---@param text string Glyph or short label to draw.
---@param font? string Font to draw it in; defaults to `marauth.create.icon`.
function PANEL:SetGlyph(text, font)
    self.glyph = text
    self.glyphFont = font or "marauth.create.icon"
end

--- Puts the tile into icon mode, drawing a material centred in the cell. Used where a choice has an icon but no model to preview, such as the eyesight opt-in.
---@realm client
---@param material IMaterial|string The icon to draw, or its material path.
function PANEL:SetIcon(material)
    self.icon = marauth.ui:GetMaterial(material)
end

--- Draws a faint ground that only shows on hover and on the current pick, so tiles at rest are just their content, then whatever content mode the tile is in. Model content paints itself as a child, so only the swatch, the glyph and the icon are drawn here.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local frac = marauth.kit.Hover(self, self:IsHovered())
    local selected = marauth.kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
    local lift = math.max(frac, selected)
    local inset = ScreenScale(1)

    self.selectedFrac = selected
    self:SetHoverFrac(lift)

    marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 8 * lift))

    if ( self.swatch ) then
        marauth.render.Draw(0, inset, inset, width - inset * 2, height - inset * 2, self.swatch)
    end

    if ( isstring(self.glyph) ) then
        draw.SimpleText(self.glyph, self.glyphFont, width / 2, height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(math.max(frac, selected), 128, 255)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if ( self.icon ) then
        local size = math.min(width, height) * Lerp(frac, 0.55, 0.68)

        marauth.render.DrawMaterial(0, ( width - size ) / 2, ( height - size ) / 2, size, size, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(math.max(frac, selected), 128, 255)), self.icon)
    end
end

--- Draws a hairline outline while hovered, the current pick's white bar along the bottom and the caption scrim over the content, so a model preview never paints over them.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintOver(width, height)
    local frac = self.kitHover or 0
    local selected = self.selectedFrac or 0

    if ( frac > 0.01 ) then
        marauth.render.DrawOutlined(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 40 * frac))
    end

    if ( selected > 0.01 ) then
        local barWide = math.floor(width * marauth.kit.Ease(selected))

        marauth.render.Draw(0, math.floor(( width - barWide ) / 2), height - 2, barWide, 2, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * selected))
    end

    if ( isstring(self:GetCaption()) ) then
        self:PaintCaption(width, height, frac)
    end
end

--- Draws the caption band along the bottom of the tile, over a scrim so a light model never swallows the text.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
---@param frac number Hover fraction in [0, 1].
function PANEL:PaintCaption(width, height, frac)
    local band = ScreenScale(6)

    marauth.render.DrawMaterial(0, 0, height - band * 2, width, band * 2, MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_GRADIENT_DOWN)
    draw.SimpleText(self:GetCaption(), "marauth.ui.caption", width / 2, height - band / 2, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 178, 255)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.tile", PANEL, "marauth.button.base")
