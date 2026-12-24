--- A captioned control for the Funnels section's action row: a letterspaced caption with a dropdown or a switch beside it, sized to fit both so the row can wrap it like any action.
---@realm client

local kit = marauth.kit

---@class marauth.funnels.control : Panel
local CONTROL = {}

function CONTROL:Init()
    self:SetTall(ScreenScale(11))
    self.caption = ""
end

--- Sets the caption, letterspaced here.
---@realm client
---@param text string
function CONTROL:SetCaption(text)
    self.caption = kit.Spaced(marauth.language:Translate(text))
    self:Fit()
end

--- Hosts a control beside the caption.
---@realm client
---@param control Panel
function CONTROL:SetControl(control)
    control:SetParent(self)
    self.control = control
    self:Fit()
end

--- Sizes the panel to the caption and the control, and places the control.
---@realm client
function CONTROL:Fit()
    local captionWide = kit.TextSize(self.caption, "marauth.kit.meta") + ScreenScale(3)
    local control = self.control
    local controlWide = 0

    if ( IsValid(control) ) then
        controlWide = isfunction(control.GetPreferredWide) and control:GetPreferredWide() or control:GetWide()
        control:SetWide(controlWide)
        control:SetPos(captionWide, math.floor(( self:GetTall() - control:GetTall() ) / 2))
    end

    self:SetWide(captionWide + controlWide + ScreenScale(2))
end

function CONTROL:Paint(width, height)
    draw.SimpleText(self.caption, "marauth.kit.meta", 0, height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.funnels.control", CONTROL, "Panel")
