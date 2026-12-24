DEFINE_BASECLASS("marauth.button.base")

--- General-purpose button panel (`marauth.button.general`): a `marauth.button.base` with a dark rounded background, hover gradient, and animated outline driven by the base hover fraction.
---@class marauth.button.general : marauth.button.base
local PANEL = {}

--- Initialises the button with wider content padding than the base.
---@realm client
function PANEL:Init()
    self:SetContentXPadding(24)
    self:SetContentYPadding(8)
end

--- Paints the button background: a dark rounded box that subtly expands toward the panel edges on hover, with a hover-faded upward gradient overlay.
---@realm client
---@param width number The panel width in pixels.
---@param height number The panel height in pixels.
function PANEL:Paint(width, height)
    local frac = self:UpdateHoverFrac()
    local pad = ScreenScale(1)
    local newWidth = Lerp(frac, width - pad, width)
    local newHeight = Lerp(frac, height - pad, height)
    local newX = Lerp(frac, pad / 2, 0)
    local newY = Lerp(frac, pad / 2, 0)

    marauth.render.Draw(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_BLACK_70)
    marauth.render.DrawMaterial(4, newX, newY, newWidth, newHeight, ColorAlpha(MARAUTH_COLOR_WHITE_10, MARAUTH_COLOR_WHITE_10.a * frac), MARAUTH_MATERIAL_GRADIENT_UP)
end

--- Paints the button's animated outline on top of its contents, cross-fading from a dark border to a bright white border as the hover fraction rises.
---@realm client
---@param width number The panel width in pixels.
---@param height number The panel height in pixels.
function PANEL:PaintOver(width, height)
    local frac = self:GetHoverFrac() or 0
    local pad = ScreenScale(1)
    local newWidth = Lerp(frac, width - pad, width)
    local newHeight = Lerp(frac, height - pad, height)
    local newX = Lerp(frac, pad / 2, 0)
    local newY = Lerp(frac, pad / 2, 0)

    marauth.render.DrawOutlined(4, newX, newY, newWidth, newHeight, ColorAlpha(MARAUTH_COLOR_BLACK, Lerp(frac, 255, 0)))
    marauth.render.DrawOutlined(4, newX, newY, newWidth, newHeight, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 76, 255)))
end

vgui.Register("marauth.button.general", PANEL, "marauth.button.base")
