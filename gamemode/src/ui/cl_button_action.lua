DEFINE_BASECLASS("marauth.button.base")

--- Letterspaced action button (`marauth.button.action`): a hairline outline at rest that fills solid on hover and inverts its label. The framework's cinematic-mono treatment, shared by the main menu, the character creator and anything else presenting a primary action.
---@class marauth.button.action : marauth.button.base
local PANEL = {}

AccessorFunc(PANEL, "bDanger", "Danger", FORCE_BOOL)
AccessorFunc(PANEL, "sActionFont", "ActionFont", FORCE_STRING)

--- Sets up the button's default size, cursor and label font. The size is a starting point only: these buttons are sized by their layout rather than by their text.
---@realm client
function PANEL:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetActionFont("marauth.ui.action")
    self:SetSize(ScreenScale(38), ScreenScale(11))
end

--- Sets the button label, applying the letterspacing treatment once at assignment rather than on every frame. Overrides the base implementation so the label never goes through `SizeToContents`.
---@realm client
---@param text string Label text.
function PANEL:SetLabel(text)
    self.spacedLabel = marauth.typography.LetterSpace(marauth.language:Translate(text))
end

--- Returns the letterspaced label as it is drawn, so callers can measure it. Nil until `SetLabel` has run.
---@realm client
---@return string|nil label
function PANEL:GetLabel()
    return self.spacedLabel
end

--- Marks the button unavailable: it stops responding to the mouse and paints at a reduced alpha. The reason is surfaced by whatever owns the button, not by the button itself.
---@realm client
---@param bEnabled boolean Whether the button accepts input.
function PANEL:SetActionEnabled(bEnabled)
    self.bDisabled = bEnabled == false

    self:SetMouseInputEnabled(!self.bDisabled)
    self:SetCursor(self.bDisabled and "arrow" or "hand")
end

--- True when the button has been disabled through `SetActionEnabled`.
---@realm client
---@return boolean
function PANEL:IsActionEnabled()
    return self.bDisabled != true
end

--- Draws the outline, the hover fill and the label, inverting the label once the fill is dense enough to read against.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    if ( !isstring(self.spacedLabel) ) then return end

    local frac = self:IsActionEnabled() and self:UpdateHoverFrac() or 0
    local accent = self:GetDanger() and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE
    local alpha = self:IsActionEnabled() and 1 or 0.35

    local fill = Lerp(frac, 0, 220) * alpha
    if ( fill > 0 ) then
        marauth.render.Draw(2, 0, 0, width, height, ColorAlpha(accent, fill))
    end

    marauth.render.DrawOutlined(2, 0, 0, width, height, ColorAlpha(accent, Lerp(frac, 102, 220) * alpha))

    local textColor = ( fill > 100 ) and MARAUTH_COLOR_BLACK or ColorAlpha(accent, 255 * alpha)
    draw.SimpleText(self.spacedLabel, self:GetActionFont(), width / 2, height / 2, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Suppresses the base class overlay; this button paints its whole presentation in `Paint`.
---@realm client
function PANEL:PaintOver()
end

vgui.Register("marauth.button.action", PANEL, "marauth.button.base")
