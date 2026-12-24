DEFINE_BASECLASS("marauth.button.base")

--- One tab in the creator's tab row (`marauth.create.railstep`): the step's name letterspaced as plain text, with no box behind it, dim at rest, brighter on hover and white while open. A tab past an incomplete step is locked: fainter, and it ignores hover and clicks.
---@class marauth.create.railstep : marauth.button.base
local STEP = {}

AccessorFunc(STEP, "iStepIndex", "StepIndex", FORCE_NUMBER)
AccessorFunc(STEP, "bActive", "Active", FORCE_BOOL)
AccessorFunc(STEP, "bLocked", "Locked", FORCE_BOOL)

--- Initialises the tab with no label.
---@realm client
function STEP:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
end

--- Sets the tab's position and name, letterspacing the name once and sizing the tab to fit it.
---@realm client
---@param index number 1-based step position.
---@param title string Step name, or `@key` phrase reference.
function STEP:SetStep(index, title)
    local kit = marauth.kit

    self:SetStepIndex(index)

    self.spacedTitle = kit.Spaced(marauth.language:Translate(title or ""))
    self:SetWide(kit.TextSize(self.spacedTitle, "marauth.kit.meta"))
end

--- The open tab and locked tabs answer neither hover nor clicks.
---@realm client
function STEP:OnCursorEntered()
    if ( self:GetActive() or self:GetLocked() ) then return end

    BaseClass.OnCursorEntered(self)
end

--- Stays silent as the cursor leaves; the row has no exit cue.
---@realm client
function STEP:OnCursorExited()
end

--- Only a tab that is neither open nor locked answers a click.
---@realm client
---@param code number The mouse button pressed.
function STEP:OnMousePressed(code)
    if ( code != MOUSE_LEFT or self:GetActive() or self:GetLocked() ) then return end

    BaseClass.OnMousePressed(self, code)
end

--- Draws the name, brightening on hover and when open. Tabs drop into place one after another as the row first appears.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function STEP:Paint(width, height)
    if ( !isstring(self.spacedTitle) ) then return end

    local kit = marauth.kit
    local rail = self:GetParent()
    local arrive = kit.Ease(math.Clamp(( RealTime() - ( rail.openTime or 0 ) - 0.1 - ( self:GetStepIndex() - 1 ) * 0.07 ) / 0.45, 0, 1))
    local frac = kit.Hover(self, self:IsHovered() and !self:GetLocked())
    local rest = self:GetLocked() and 40 or 100
    local active = kit.Damp(self.activeFrac or 0, self:GetActive() and 1 or 0)

    self.activeFrac = active

    draw.SimpleText(self.spacedTitle, "marauth.kit.meta", 0, height / 2 - ( 1 - arrive ) * ScreenScale(4), ColorAlpha(MARAUTH_COLOR_WHITE, math.max(Lerp(frac, rest, 210), 255 * active) * arrive), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Suppresses the base class overlay; the tab paints its whole presentation in `Paint`.
---@realm client
function STEP:PaintOver()
end

vgui.Register("marauth.create.railstep", STEP, "marauth.button.base")

--- The creator's tab row (`marauth.create.rail`): one plain text tab per step, spaced along a line, with a short white bar that glides under the open tab.
---@class marauth.create.rail : Panel
local PANEL = {}

AccessorFunc(PANEL, "fnPick", "OnPick")

--- Initialises an empty row.
---@realm client
function PANEL:Init()
    self.segments = {}
    self.openTime = RealTime()
    self.activeIndex = 1
    self.indicatorX = 0
    self.indicatorWide = 0
    self.bIndicatorPlaced = false
end

--- Builds one tab per step definition, replacing whatever the row held before.
---@realm client
---@param steps table Ordered array of step definitions.
function PANEL:SetSteps(steps)
    for i = 1, #self.segments do
        if ( IsValid(self.segments[i]) ) then
            self.segments[i]:Remove()
        end
    end

    self.segments = {}
    self.bIndicatorPlaced = false

    for i = 1, #steps do
        local segment = vgui.Create("marauth.create.railstep", self)
        segment:SetStep(i, steps[i].title or steps[i].id)
        segment.DoClick = function() self:Pick(i) end

        self.segments[i] = segment
    end

    self:InvalidateLayout()
end

--- Marks which tab is open and locks every tab past the furthest one the player may open.
---@realm client
---@param index number The open step index.
---@param reachable? number The furthest step that may be opened; every step when omitted.
function PANEL:SetActive(index, reachable)
    reachable = reachable or #self.segments
    self.activeIndex = index

    for i = 1, #self.segments do
        local segment = self.segments[i]
        if ( !IsValid(segment) ) then continue end

        segment:SetActive(i == index)
        segment:SetLocked(i > reachable)
        segment:SetCursor(( i == index or i > reachable ) and "arrow" or "hand")
    end
end

--- Routes a click on a tab to the row's callback.
---@realm client
---@param index number The clicked step index.
function PANEL:Pick(index)
    local callback = self:GetOnPick()
    if ( !isfunction(callback) ) then return end

    callback(index)
end

--- The space between two tabs.
---@realm client
---@return number gap
function PANEL:GetGap()
    return ScreenScale(12)
end

--- The width the tabs need side by side, for a parent that centres the row.
---@realm client
---@return number wide
function PANEL:GetContentWide()
    local wide = 0

    for i = 1, #self.segments do
        wide = wide + self.segments[i]:GetWide()
    end

    return wide + self:GetGap() * math.max(0, #self.segments - 1)
end

--- Lays the tabs out from the left at their own widths.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    local x = 0

    for i = 1, #self.segments do
        local segment = self.segments[i]

        segment:SetPos(x, 0)
        segment:SetTall(height)

        x = x + segment:GetWide() + self:GetGap()
    end
end

--- Glides the bar toward the open tab.
---@realm client
function PANEL:Think()
    local segment = self.segments[self.activeIndex]
    if ( !IsValid(segment) ) then return end

    local targetX = segment:GetX()
    local targetWide = segment:GetWide()

    if ( !self.bIndicatorPlaced ) then
        self.indicatorX = targetX
        self.indicatorWide = targetWide
        self.bIndicatorPlaced = true
        return
    end

    self.indicatorX = marauth.kit.Damp(self.indicatorX, targetX)
    self.indicatorWide = marauth.kit.Damp(self.indicatorWide, targetWide)
end

function PANEL:Paint(width, height)
end

--- Draws the bar under the open tab, growing out from its middle as the row first appears.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintOver(width, height)
    if ( !self.bIndicatorPlaced ) then return end

    local grow = marauth.kit.Ease(math.Clamp(( RealTime() - self.openTime - 0.4 ) / 0.45, 0, 1))
    local barWide = math.floor(self.indicatorWide * grow)

    marauth.render.Draw(0, math.floor(self.indicatorX + ( self.indicatorWide - barWide ) / 2), height - 2, barWide, 2, MARAUTH_COLOR_WHITE)
end

vgui.Register("marauth.create.rail", PANEL, "Panel")
