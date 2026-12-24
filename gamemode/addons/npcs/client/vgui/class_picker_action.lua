DEFINE_BASECLASS("marauth.button.base")

--- Action button (JOIN and custom actions) shown in the class picker menu.
---@class marauth.npc.class_picker.action : marauth.button.base
local PANEL = {}

--- Initializes the action button's font, colors, alignment and padding.
---@realm client
function PANEL:Init()
    self:SetFont("marauth.npc.action")
    self:SetTextColor(MARAUTH_COLOR_WHITE_40)
    self:SetContentAlignment(5)

    self:SetContentXPadding(16)
    self:SetContentYPadding(8)
end

--- Plays the hover sound and brightens the text when the cursor enters.
---@realm client
function PANEL:OnCursorEntered()
    marauth.client:EmitSound(MARAUTH_SOUNDS_BUTTON_HOVER, 75, 100, 1, CHAN_STATIC)
    self:SetTextColor(MARAUTH_COLOR_WHITE)
end

--- Plays the exit sound and dims the text when the cursor leaves.
---@realm client
function PANEL:OnCursorExited()
    marauth.client:EmitSound(MARAUTH_SOUNDS_BUTTON_HOVER, 75, 100, 0.1, CHAN_STATIC)
    self:SetTextColor(MARAUTH_COLOR_WHITE_40)
end

--- Draws the animated hover background, gradients and shadows for the button.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local frac = self:UpdateHoverFrac()
    local pad = ScreenScale(2)
    local newWidth = Lerp(frac, width - pad, width)
    local newHeight = Lerp(frac, height - pad, height)
    local newX = Lerp(frac, pad / 2, 0)
    local newY = Lerp(frac, pad / 2, 0)

    newWidth = newWidth - ScreenScale(2)
    newHeight = newHeight - ScreenScale(2)
    newX = newX + ScreenScale(1)
    newY = newY + ScreenScale(1)

    marauth.render.Draw(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_WHITE, marauth.render.BLUR)
    marauth.render.Draw(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_BLACK_40)
    marauth.render.DrawMaterial(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_RIGHT)
    marauth.render.DrawMaterial(4, newX, newY, newWidth, newHeight, MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_DOWN)
    marauth.render.Rect(newX, newY, newWidth, newHeight):Rad(4):Color(MARAUTH_COLOR_BLACK_20):Shadow(17, 12, 0, 0, true):Draw()
end

vgui.Register("marauth.npc.class_picker.action", PANEL, "marauth.button.base")
