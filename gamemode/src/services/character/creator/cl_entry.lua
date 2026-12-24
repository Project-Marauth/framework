DEFINE_BASECLASS("DTextEntry")

--- The creator's name field (`marauth.create.entry`): large type straight on the menu over the kit's underline, a faint rule at rest that a bright one sweeps out over from the centre while the field has focus. No slab behind it, so it reads like the kit fields in the F1 menu, only bigger, because the name is the one thing typed in the whole creator.
---@class marauth.create.entry : DTextEntry
local PANEL = {}

--- Sets up the entry's font and colours, and suppresses Derma's own border and background.
---@realm client
function PANEL:Init()
    self:SetFont("marauth.create.entry")
    self:SetTextColor(MARAUTH_COLOR_WHITE)
    self:SetCursorColor(MARAUTH_COLOR_WHITE)
    self:SetHighlightColor(MARAUTH_COLOR_WHITE_30)
    self:SetDrawBorder(false)
    self:SetPaintBackground(false)
    self:SetDrawLanguageID(false)
    self:SetPlaceholderColor(MARAUTH_COLOR_WHITE_20)
end

--- Draws the entry text, the placeholder while empty, and the underline with its focus sweep.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local kit = marauth.kit
    local focus = kit.Hover(self, self:HasFocus())
    local hover = kit.Damp(self.fieldHover or 0, self:IsHovered() and 1 or 0)

    self.fieldHover = hover

    self:DrawTextEntryText(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE)

    local placeholder = self:GetPlaceholderText()
    if ( self:GetText() == "" and isstring(placeholder) and placeholder != "" ) then
        draw.SimpleText(placeholder, "marauth.create.entry", ScreenScale(1), height / 2, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    marauth.render.Draw(0, 0, height - 1, width, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 30 + 20 * hover))

    if ( focus <= 0.01 ) then return end

    local lineWide = width * kit.Ease(focus)
    marauth.render.Draw(0, ( width - lineWide ) / 2, height - 2, lineWide, 2, ColorAlpha(MARAUTH_COLOR_WHITE, 220 * focus))
end

vgui.Register("marauth.create.entry", PANEL, "DTextEntry")
