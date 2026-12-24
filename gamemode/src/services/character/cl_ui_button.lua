DEFINE_BASECLASS("marauth.button.base")

--- Styled main-menu button derived from the base button, with gradient and shadow painting.
---@class marauth.main.button : marauth.button.base
local PANEL = {}

--- Sets up the button's font and content padding.
---@realm client
function PANEL:Init()
    self:SetFont("marauth.main.button")

    self:SetContentXPadding(64)
    self:SetContentYPadding(8)

    local pad = ScreenScale(1)
    self:DockPadding(pad / 2, pad / 2, pad / 2, pad / 2)
end

--- Sets the button label, upper-casing it and resizing to fit the content.
---@realm client
---@param text string Label text to display.
function PANEL:SetText(text)
    BaseClass.SetText(self, text:upper())

    self:SizeToContents()
end

--- Draws the button's gradient fill and shadows, animated by the hover fraction.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local frac = self:UpdateHoverFrac()
    local pad = ScreenScale(1)
    local newWidth = Lerp(frac, width - pad, width)
    local newHeight = Lerp(frac, height - pad, height)
    local newX = Lerp(frac, pad / 2, 0)
    local newY = Lerp(frac, pad / 2, 0)

    marauth.render.Draw(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_BLACK)

    marauth.render.DrawMaterial(4, newX, newY, newWidth / 2, newHeight, MARAUTH_COLOR_BLACK, MARAUTH_MATERIAL_GRADIENT_LEFT)
    marauth.render.DrawMaterial(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_DOWN)
    marauth.render.DrawMaterial(4, newX + newWidth / 2, newY, newWidth / 2, newHeight, MARAUTH_COLOR_BLACK, MARAUTH_MATERIAL_GRADIENT_RIGHT)

    marauth.render.Draw(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_BLACK_40)
    marauth.render.DrawMaterial(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_WHITE_20, MARAUTH_MATERIAL_GRADIENT_UP)

    marauth.render.Rect(newX, newY, newWidth, newHeight):Rad(4):Color(MARAUTH_COLOR_BLACK_40):Shadow(17, 12, 0, 0, true):Draw()
end

--- Draws the hover-state outline and shadow overlay on top of the button.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintOver(width, height)
    local frac = self:GetHoverFrac() or 0
    local pad = ScreenScale(1)
    local newWidth = Lerp(frac, width - pad, width)
    local newHeight = Lerp(frac, height - pad, height)
    local newX = Lerp(frac, pad / 2, 0)
    local newY = Lerp(frac, pad / 2, 0)

    marauth.render.DrawOutlined(4, newX, newY, newWidth, newHeight, ColorAlpha(MARAUTH_COLOR_BLACK, Lerp(frac, 255, 0)))
    marauth.render.DrawOutlined(4, newX, newY, newWidth, newHeight, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 51, 255)))

    marauth.render.Rect(newX, newY, newWidth, newHeight):Rad(4):Color(ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 0, 25))):Shadow(17, 12, 0, 0, true):Draw()
    marauth.render.Rect(newX, newY, newWidth, newHeight):Rad(4):Color(ColorAlpha(MARAUTH_COLOR_BLACK, Lerp(frac, 0, 76))):Shadow(17, 12, 0, 0, true):Draw()
end

vgui.Register("marauth.main.button", PANEL, "marauth.button.base")
