DEFINE_BASECLASS("marauth.button.base")

local kit = marauth.kit

--- Most capacity pips a role card draws before it shows its occupancy as a rail instead.
local MAX_PIPS = 16

---@class marauth.npc.class_picker.role : marauth.button.base
--- A role card in the class picker list: a large ghost numeral, the role's name, its capacity as one pip per seat (or a rail for large rosters), and a status tag. Selection glows in the faction's colour from the left edge and draws a full-height accent bar.
local PANEL = {}

--- Sizes the card and clears the button text the base class would draw.
---@realm client
function PANEL:Init()
    BaseClass.Init(self)

    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(26))
    self:Dock(TOP)
    self:DockMargin(0, 0, 0, ScreenScale(1))

    self.accent = MARAUTH_COLOR_WHITE
    self.count = 0
    self.selectedFrac = 0
end

--- Binds the card to a role: its roster number, its name and the faction accent it glows in.
---@realm client
---@param index number Position in the roster, drawn as a two-digit numeral.
---@param name string Role name.
---@param accent Color Faction accent.
function PANEL:SetRole(index, name, accent)
    self.numberText = string.format("%02d", index)
    self.name = string.upper(tostring(name or ""))
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
    self.fittedWide = nil
end

--- Updates the seats taken, the cap (nil when uncapped) and whether the local character holds this role.
---@realm client
---@param count number Players in the role.
---@param cap number|nil Seats in the role, or nil when it has no cap.
---@param bCurrent boolean Whether the local character holds the role.
function PANEL:SetOccupancy(count, cap, bCurrent)
    self.count = count
    self.cap = isnumber(cap) and cap > 0 and cap or nil
    self.bCurrent = bCurrent == true
    self.occupancyText = self.cap and marauth.language:Get("npcs.occupancy", count, self.cap) or marauth.language:Get("npcs.occupancy.open", count)

    local tag

    if ( self.bCurrent ) then
        tag = marauth.language:Get("npcs.tag.current")
    elseif ( self.cap and count >= self.cap ) then
        tag = marauth.language:Get("npcs.tag.full")
    end

    self.tagText = tag and kit.Spaced(tag) or nil
    self.fittedWide = nil
end

--- Fades the card in with its parent's reveal cascade.
---@realm client
function PANEL:Think()
    kit.ApplyReveal(self)
end

--- Draws the capacity under the name: one pip per seat, lit for each player, or a hairline rail when the roster is too large for pips. Returns the right edge drawn to.
---@realm client
---@param x number Left edge.
---@param y number Vertical centre.
---@param hover number Hover fraction.
---@return number right
function PANEL:PaintCapacity(x, y, hover)
    local bFull = self.cap and self.count >= self.cap
    local litColor = bFull and !self.bCurrent and MARAUTH_COLOR_ERROR or ColorAlpha(self.accent, Lerp(hover, 190, 255))

    if ( !self.cap ) then return x end

    if ( self.cap <= MAX_PIPS ) then
        local pip = math.max(2, math.floor(ScreenScale(2.4)))
        local tall = math.max(2, math.floor(ScreenScale(1.6)))
        local gap = math.max(1, math.floor(ScreenScale(0.8)))
        local top = math.floor(y - tall / 2)

        for i = 1, self.cap do
            marauth.render.Draw(0, x, top, pip, tall, i <= self.count and litColor or MARAUTH_COLOR_WHITE_10)
            x = x + pip + gap
        end

        return x - gap
    end

    local railWide = math.floor(ScreenScale(36))
    local fill = math.floor(railWide * math.Clamp(self.count / self.cap, 0, 1))

    marauth.render.Draw(0, x, math.floor(y), railWide, 1, MARAUTH_COLOR_WHITE_10)

    if ( fill > 0 ) then
        marauth.render.Draw(0, x, math.floor(y) - 1, fill, 2, litColor)
    end

    return x + railWide
end

--- Paints the card: hover wash, the accent glow and bar of a selected card, the ghost numeral, the name, the capacity line and the status tag.
---@realm client
---@param width number
---@param height number
function PANEL:Paint(width, height)
    local hover = kit.Hover(self, self:IsHovered() or self:GetSelected())
    self.selectedFrac = kit.Damp(self.selectedFrac, self:GetSelected() and 1 or 0, MARAUTH_KIT_DAMP_SMOOTH)

    local selected = self.selectedFrac
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local accent = self.accent

    kit.Wash(width, height, hover, 8)

    if ( selected > 0.01 ) then
        marauth.render.DrawMaterial(0, 0, 0, math.floor(width * 0.7), height, ColorAlpha(accent, 34 * selected), MARAUTH_MATERIAL_GRADIENT_LEFT)
    end

    local barTall = math.floor(height * Lerp(selected, 0.3, 1))
    marauth.render.Draw(0, 0, math.floor(( height - barTall ) / 2), selected > 0.5 and 2 or 1, barTall, ColorAlpha(accent, Lerp(selected, 90, 235)))

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    local inset = ScreenScale(5) + selected * ScreenScale(1.5)
    local numeralWide = kit.TextSize("00", "marauth.kit.numeral")

    draw.SimpleText(self.numberText or "", "marauth.kit.numeral", inset + hover * ScreenScale(1), height / 2 + slide, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(math.max(hover, selected), 28, 70)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local x = inset + numeralWide + ScreenScale(5)
    local right = width - ScreenScale(4)

    if ( self.tagText ) then
        local tagColor = self.bCurrent and ColorAlpha(accent, 235) or MARAUTH_COLOR_ERROR
        draw.SimpleText(self.tagText, "marauth.kit.meta", right, height / 2 + slide, tagColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        right = right - kit.TextSize(self.tagText, "marauth.kit.meta") - ScreenScale(4)
    end

    local maxWide = right - x
    if ( self.fittedWide != maxWide ) then
        self.fittedWide = maxWide
        self.fittedName = kit.Ellipsize(self.name or "", "marauth.kit.title", maxWide)
    end

    draw.SimpleText(self.fittedName or "", "marauth.kit.title", x, height * 0.38 + slide, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(hover, 200, 255)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local lineY = height * 0.72 + slide
    local capacityRight = self:PaintCapacity(x, lineY, hover)
    local textX = capacityRight > x and capacityRight + ScreenScale(3) or x

    draw.SimpleText(self.occupancyText or "", "marauth.kit.small", textX, lineY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Draws nothing over the card; the base button's label stays hidden.
---@realm client
function PANEL:PaintOver()
end

vgui.Register("marauth.npc.class_picker.role", PANEL, "marauth.button.base")
