DEFINE_BASECLASS("DLabel")

--- Styled label using the framework `marauth.text` font with a drop shadow that auto-resizes to fit its text.
---@class marauth.text : DLabel
local PANEL = {}

--- Applies the framework text colour, font and drop shadow.
---@realm client
function PANEL:Init()
    self:SetTextColor(MARAUTH_COLOR_WHITE)
    self:SetFont("marauth.text")
    self:SetExpensiveShadow(2, MARAUTH_COLOR_BLACK_80)
end

--- Sets the label text and resizes the panel to fit its content.
---@realm client
---@param text string Text to display.
function PANEL:SetText(text)
    BaseClass.SetText(self, text)

    self:SetSize(self:GetContentSize())
end

vgui.Register("marauth.text", PANEL, "DLabel")
