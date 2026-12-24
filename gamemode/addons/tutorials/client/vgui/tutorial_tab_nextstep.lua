--- The checklist's call-out for the step to do now: a letterspaced caption with the step count, the step's name and hint wrapped to the pane, and the action that finishes a manual step, all behind one hairline bar on the left.
---@realm client

local kit = marauth.kit

---@class marauth.tutorial.nextstep : EditablePanel
--- Call-out for a guide's current step.
local NEXT = {}

function NEXT:Init()
    self:SetMouseInputEnabled(true)
    self.nameLines = {}
    self.hintLines = {}
end

--- Binds the step and where it sits among the guide's counted steps.
---@realm client
---@param step table Step definition.
---@param ordinal number Position among the counted steps.
---@param total number Number of counted steps.
function NEXT:SetStep(step, ordinal, total)
    self.spacedCaption = kit.Spaced(marauth.language:Get("tutorials.nextstep.caption"))
    self.spacedCount = kit.Spaced(marauth.language:Get("tutorials.nextstep.count", ordinal or 1, total or 1))
    self.name = tostring(marauth.language:Translate(step.Name or step.ID or ""))
    self.hint = isstring(step.Hint) and step.Hint != "" and marauth.language:Translate(step.Hint) or nil
    self.layoutWide = nil
    self:InvalidateLayout(true)
end

--- Adds the primary action beneath the hint, such as marking a manual step done.
---@realm client
---@param text string
---@param callback fun(button: Panel)
---@param tip? string
---@param tipBody? string
---@return Panel action
function NEXT:SetAction(text, callback, tip, tipBody)
    if ( IsValid(self.action) ) then
        self.action:Remove()
    end

    self.action = kit.Action(self, text, callback, { bPrimary = true, tip = tip, tipBody = tipBody })
    self.layoutWide = nil
    self:InvalidateLayout(true)

    return self.action
end

--- Left edge of the call-out's content, past the bar.
---@realm client
---@return number
function NEXT:GetInset()
    return ScreenScale(5)
end

function NEXT:PerformLayout(width)
    if ( self.layoutWide == width or !self.name ) then return end

    self.layoutWide = width

    local inset = self:GetInset()
    local textWide = math.max(ScreenScale(20), width - inset)

    self.nameLines = kit.WrapText(self.name, "marauth.kit.title", textWide)
    self.hintLines = self.hint and kit.WrapText(self.hint, "marauth.kit.small", textWide) or {}

    local _, nameTall = kit.TextSize("A", "marauth.kit.title")
    local _, smallTall = kit.TextSize("A", "marauth.kit.small")
    self.nameTall = nameTall
    self.smallTall = smallTall

    local y = ScreenScale(8) + #self.nameLines * nameTall

    if ( #self.hintLines > 0 ) then
        y = y + ScreenScale(1) + #self.hintLines * smallTall
    end

    if ( IsValid(self.action) ) then
        y = y + ScreenScale(4)
        self.action:SetPos(inset, y)
        y = y + self.action:GetTall()
    end

    self:SetTall(math.ceil(y + ScreenScale(1)))
end

function NEXT:Think()
    kit.ApplyReveal(self)
end

function NEXT:Paint(width, height)
    if ( !self.name ) then return end

    local inset = self:GetInset()
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)

    marauth.render.Draw(0, 0, 0, 1, height, MARAUTH_COLOR_WHITE_60)

    draw.SimpleText(self.spacedCaption, "marauth.kit.meta", inset, slide, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(self.spacedCount, "marauth.kit.meta", width, slide, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

    local y = ScreenScale(8) + slide

    for i = 1, #self.nameLines do
        draw.SimpleText(self.nameLines[i], "marauth.kit.title", inset, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + self.nameTall
    end

    if ( #self.hintLines == 0 ) then return end

    y = y + ScreenScale(1)

    for i = 1, #self.hintLines do
        draw.SimpleText(self.hintLines[i], "marauth.kit.small", inset, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + self.smallTall
    end
end

vgui.Register("marauth.tutorial.nextstep", NEXT, "EditablePanel")
