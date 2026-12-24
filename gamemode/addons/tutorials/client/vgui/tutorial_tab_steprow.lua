--- A checklist step: a marker on a vertical rail that runs through the guide's steps, the step's name, and its instructions wrapped beneath. Finished steps fill their marker and light the rail below them; the step to do now gets a pulsing marker and a faint wash.
---@realm client

local kit = marauth.kit

---@class marauth.tutorial.step : Panel
--- One step of a guide's checklist.
local STEP = {}

--- Name colour per step state.
local NAME_COLORS = {
    complete = MARAUTH_COLOR_WHITE_50,
    active = MARAUTH_COLOR_WHITE,
    pending = MARAUTH_COLOR_WHITE_80,
    optional = MARAUTH_COLOR_WHITE_60,
}

--- Instruction colour per step state.
local DESCRIPTION_COLORS = {
    complete = MARAUTH_COLOR_WHITE_30,
    active = MARAUTH_COLOR_WHITE_60,
    pending = MARAUTH_COLOR_WHITE_40,
    optional = MARAUTH_COLOR_WHITE_30,
}

--- Seconds one pulse of the current step's marker takes.
local PULSE_PERIOD = 1.6

function STEP:Init()
    self:SetMouseInputEnabled(false)
    self.nameLines = {}
    self.descriptionLines = {}
    self.nameTall = 0
    self.smallTall = 0
end

--- Binds the step, its state and where it sits on the rail.
---@realm client
---@param step table Step definition.
---@param state string One of the `marauth.tutorial.ui.STEP_STATE_*` constants.
---@param bFirst boolean Whether this is the first step, which has no rail above it.
---@param bLast boolean Whether this is the last step, which has no rail below it.
---@param bAfterComplete boolean Whether the step above is finished, which lights the rail leading in.
---@param completedAt? number Unix time the step was finished.
function STEP:SetStep(step, state, bFirst, bLast, bAfterComplete, completedAt)
    local ui = marauth.tutorial.ui

    self.name = tostring(marauth.language:Translate(step.Name or step.ID or ""))
    self.description = isstring(step.Description) and step.Description != "" and marauth.language:Translate(step.Description) or nil
    self.state = state
    self.bFirst = bFirst
    self.bLast = bLast
    self.bAfterComplete = bAfterComplete
    self.nameFont = state == ui.STEP_STATE_ACTIVE and "marauth.kit.strong" or "marauth.kit.body"
    self.meta = nil

    if ( state == ui.STEP_STATE_COMPLETE and isnumber(completedAt) and completedAt > 0 ) then
        self.meta = kit.Spaced(kit.RelativeTime(completedAt))
    elseif ( state == ui.STEP_STATE_OPTIONAL ) then
        self.meta = kit.Spaced(marauth.language:Get("tutorials.step.optional"))
    end

    self.layoutWide = nil
    self:InvalidateLayout(true)
end

--- Left edge of the step's text, past the marker column.
---@realm client
---@return number
function STEP:GetTextX()
    return ScreenScale(10)
end

--- Space above the name and below the instructions.
---@realm client
---@return number
function STEP:GetPadding()
    return ScreenScale(3)
end

function STEP:PerformLayout(width)
    if ( self.layoutWide == width or !self.nameFont ) then return end

    self.layoutWide = width

    local textX = self:GetTextX()
    local metaWide = self.meta and ( kit.TextSize(self.meta, "marauth.kit.meta") + ScreenScale(4) ) or 0
    local minWide = ScreenScale(20)

    self.nameLines = kit.WrapText(self.name, self.nameFont, math.max(minWide, width - textX - metaWide))
    self.descriptionLines = self.description and kit.WrapText(self.description, "marauth.kit.small", math.max(minWide, width - textX)) or {}

    local _, nameTall = kit.TextSize("A", self.nameFont)
    local _, smallTall = kit.TextSize("A", "marauth.kit.small")
    self.nameTall = nameTall
    self.smallTall = smallTall

    local tall = self:GetPadding() * 2 + #self.nameLines * nameTall
    if ( #self.descriptionLines > 0 ) then
        tall = tall + ScreenScale(1) + #self.descriptionLines * smallTall
    end

    self:SetTall(math.ceil(tall))
end

function STEP:Think()
    kit.ApplyReveal(self)
end

--- Draws the rail segments above and below the marker.
---@realm client
---@param x number
---@param markerY number
---@param height number
function STEP:PaintRail(x, markerY, height)
    local gap = ScreenScale(3)

    if ( !self.bFirst ) then
        marauth.render.Draw(0, x, 0, 1, math.max(0, markerY - gap), self.bAfterComplete and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_10)
    end

    if ( !self.bLast ) then
        local bLit = self.state == marauth.tutorial.ui.STEP_STATE_COMPLETE
        marauth.render.Draw(0, x, markerY + gap, 1, math.max(0, height - markerY - gap), bLit and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_10)
    end
end

--- Draws the state marker: a filled dot when finished, a pulsing ring and dot for the step to do now, a hollow ring otherwise.
---@realm client
---@param x number Marker centre.
---@param y number Marker centre.
function STEP:PaintMarker(x, y)
    local ui = marauth.tutorial.ui
    local state = self.state

    if ( state == ui.STEP_STATE_COMPLETE ) then
        marauth.render.DrawCircle(x, y, ScreenScale(3), MARAUTH_COLOR_WHITE_80)
        return
    end

    if ( state == ui.STEP_STATE_ACTIVE ) then
        local pulse = ( RealTime() % PULSE_PERIOD ) / PULSE_PERIOD
        marauth.render.DrawCircleOutlined(x, y, Lerp(kit.Ease(pulse), ScreenScale(3.5), ScreenScale(7)), ColorAlpha(MARAUTH_COLOR_WHITE, 110 * ( 1 - pulse )), 1)
        marauth.render.DrawCircle(x, y, ScreenScale(3.5), MARAUTH_COLOR_WHITE)
        return
    end

    if ( state == ui.STEP_STATE_OPTIONAL ) then
        marauth.render.DrawCircleOutlined(x, y, ScreenScale(2.5), MARAUTH_COLOR_WHITE_30, 1)
        return
    end

    marauth.render.DrawCircleOutlined(x, y, ScreenScale(3), MARAUTH_COLOR_WHITE_50, 1)
end

function STEP:Paint(width, height)
    if ( !self.state ) then return end

    local state = self.state
    local pad = self:GetPadding()
    local textX = self:GetTextX()
    local railX = math.floor(ScreenScale(3.5))
    local markerY = math.floor(pad + self.nameTall / 2)
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)

    if ( state == marauth.tutorial.ui.STEP_STATE_ACTIVE ) then
        kit.Wash(width, height, 1, 7)
    end

    self:PaintRail(railX, markerY, height)
    self:PaintMarker(railX + 0.5, markerY)

    if ( self.meta ) then
        draw.SimpleText(self.meta, "marauth.kit.meta", width - ScreenScale(1), markerY + slide, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local y = pad + slide
    local nameColor = NAME_COLORS[state] or MARAUTH_COLOR_WHITE

    for i = 1, #self.nameLines do
        draw.SimpleText(self.nameLines[i], self.nameFont, textX, y, nameColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + self.nameTall
    end

    if ( #self.descriptionLines == 0 ) then return end

    y = y + ScreenScale(1)

    local descriptionColor = DESCRIPTION_COLORS[state] or MARAUTH_COLOR_WHITE_40
    for i = 1, #self.descriptionLines do
        draw.SimpleText(self.descriptionLines[i], "marauth.kit.small", textX, y, descriptionColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + self.smallTall
    end
end

vgui.Register("marauth.tutorial.step", STEP, "Panel")
