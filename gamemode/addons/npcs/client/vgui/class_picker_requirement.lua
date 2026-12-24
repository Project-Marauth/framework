local kit = marauth.kit

--- A live class requirement row in the menu kit's type: a monochrome icon, the label, the current and required values, and a progress rail.
---@class marauth.npc.class_picker.requirement : Panel
local PANEL = {}

--- Sizes the row to one line of kit type, docks it to the top of its page and keeps it out of the mouse.
---@realm client
function PANEL:Init()
    self:SetTall(ScreenScale(12))
    self:Dock(TOP)
    self:DockMargin(0, 0, 0, 0)
    self:SetMouseInputEnabled(false)
end

--- Binds this row to the same evaluator used by the server's role eligibility checks.
---@realm client
---@param definition table Requirement definition.
---@param class table Selected class.
function PANEL:SetRequirement(definition, class)
    self.definition = definition
    self.class = class
    self:RefreshValue()
end

--- Refreshes live totals and pass state without rebuilding the menu.
---@realm client
function PANEL:RefreshValue()
    local client = marauth.client
    local character = IsValid(client) and client:GetCharacter() or nil
    local bOk, current, required, bPassed = pcall(self.definition.evaluate, client, character, self.class)
    self.current = bOk and current or nil
    self.required = bOk and required or nil
    self.bPassed = bOk and current != nil and bPassed != false
    self.nextRefresh = RealTime() + 0.25
end

--- Applies the kit reveal, re-evaluates the requirement on its interval and damps the rail toward its target.
---@realm client
function PANEL:Think()
    kit.ApplyReveal(self)

    if ( self.definition and RealTime() >= (self.nextRefresh or 0) ) then
        self:RefreshValue()
    end

    local target = self.bPassed and 1 or 0
    if ( isnumber(self.current) and isnumber(self.required) and self.required > 0 ) then
        target = math.Clamp(self.current / self.required, 0, 1)
    end

    self.progressFraction = kit.Damp(self.progressFraction or 0, target, MARAUTH_KIT_DAMP_SMOOTH)
end

--- Formats numeric totals with thousands separators and retains named states for nonnumeric gates.
---@realm client
---@param value any
---@return string
function PANEL:FormatValue(value)
    if ( isnumber(value) ) then return string.Comma(math.floor(value)) end

    return value != nil and tostring(marauth.language:Translate(value)) or marauth.language:Get("npcs.requirement.unavailable")
end

--- Paints the icon, the ellipsised label, the current value with its required suffix and the progress rail, sliding up as it reveals.
---@realm client
---@param width number
---@param height number
function PANEL:Paint(width, height)
    local definition = self.definition
    if ( !definition ) then return end

    local reveal = kit.Reveal(self)
    local slide = ( 1 - reveal ) * ScreenScale(2)
    local textY = ( height - 2 ) / 2 + slide
    local inset = ScreenScale(3)
    local iconSize = math.floor(height * 0.5)
    local icon = marauth.ui:GetMaterial(definition.icon)
    local bIcon = icon and !icon:IsError()
    local textX = bIcon and inset + iconSize + ScreenScale(3) or inset

    if ( bIcon ) then
        surface.SetMaterial(icon)
        surface.SetDrawColor(MARAUTH_COLOR_WHITE_80)
        surface.DrawTexturedRect(inset, math.floor(textY - iconSize / 2), iconSize, iconSize)
    end

    local bPassed = self.bPassed == true
    local valueColor = bPassed and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_ERROR
    local current = self:FormatValue(self.current)
    local suffix = self.required != nil and " / " .. self:FormatValue(self.required) or ""
    local right = width - ScreenScale(2)
    local suffixWide = kit.TextSize(suffix, "marauth.kit.small")
    local currentWide = kit.TextSize(current, "marauth.kit.body")
    local valueRight = right - suffixWide
    local labelRight = valueRight - currentWide - ScreenScale(3)
    local label = kit.Ellipsize(tostring(marauth.language:Translate(definition.label or "")), "marauth.kit.body", labelRight - textX)

    draw.SimpleText(label, "marauth.kit.body", textX, textY, MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(current, "marauth.kit.body", valueRight, textY, valueColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText(suffix, "marauth.kit.small", right, textY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    local fillWide = math.max(0, width - textX) * ( self.progressFraction or 0 ) * reveal
    if ( fillWide < 1 ) then return end

    local fillColor = bPassed and ColorAlpha(MARAUTH_COLOR_WHITE, 200) or kit.Lift(MARAUTH_COLOR_ERROR)
    marauth.render.Draw(0, textX, height - 2, math.floor(fillWide), 2, fillColor)
end

vgui.Register("marauth.npc.class_picker.requirement", PANEL, "Panel")
