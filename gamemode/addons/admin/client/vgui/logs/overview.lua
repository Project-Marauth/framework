--- The overview above the Logs feed, after the platform's stat band and activity bars: the last day's total, the busiest area, staff and moderation counts and who is online, then one bar per half hour. Picking a bar narrows the feed to that half hour, the way the platform opens a bar's period.
---@realm client

local logs = marauth.admin.logs
local kit = marauth.kit

--- Seconds the bars take to grow in.
local BAR_GROW_TIME = 0.56

--- Seconds between one bar starting to grow and the next.
local BAR_STAGGER = 0.014

---@class marauth.admin.logs.overview : Panel
--- Stat band and activity bars. Fed with `SetStats`; picking a bar calls `OnPickBar(from, to)`.
local OVERVIEW = {}

function OVERVIEW:Init()
    self:SetMouseInputEnabled(true)
    self:SetCursor("arrow")

    self.cells = {}
    self.stats = nil
    self.growStart = 0
    self.hoverIndex = nil
    self.hoverFrac = {}
    self.layoutWide = nil
end

--- Binds new totals. The bars grow in again only when the first totals arrive, so a refresh never replays the animation under someone reading it.
---@realm client
---@param stats table As sent by `logs.stats`.
---@param online number Players connected now.
function OVERVIEW:SetStats(stats, online)
    local bFirst = self.stats == nil

    self.stats = stats
    self.online = online

    if ( bFirst ) then
        self.growStart = RealTime()
    end

    self:BuildCells()
end

--- Marks the period the feed is narrowed to, so its bars stay lit.
---@realm client
---@param from number|nil
---@param to number|nil
function OVERVIEW:SetRange(from, to)
    self.rangeFrom = from
    self.rangeTo = to
end

--- The busiest category in the totals, by name.
---@realm client
---@return string name
function OVERVIEW:GetBusiest()
    local stats = self.stats
    if ( !istable(stats) or !istable(stats.categories) ) then return marauth.language:Get("admin.panel.logs.busiest.none") end

    local bestID, bestCount = nil, 0

    for id, count in pairs(stats.categories) do
        if ( count > bestCount ) then
            bestID, bestCount = id, count
        end
    end

    local category = bestID and logs.categoryByID[bestID]

    return category and marauth.language:Translate(category.name) or marauth.language:Get("admin.panel.logs.busiest.none")
end

--- Rebuilds the stat cells' text from the totals.
---@realm client
function OVERVIEW:BuildCells()
    local stats = self.stats or { categories = {}, total = 0 }
    local categories = stats.categories or {}
    local title = marauth.language:Get(stats.person and "admin.panel.logs.overview.title.person" or "admin.panel.logs.overview.title")

    self.cells = {
        { caption = kit.Spaced(title), value = logs:FormatCount(stats.total or 0) },
        { caption = kit.Spaced(marauth.language:Get("admin.panel.logs.overview.busiest")), value = self:GetBusiest(), bText = true },
        { caption = kit.Spaced(marauth.language:Get("admin.panel.logs.overview.staff")), value = logs:FormatCount(categories.staff or 0) },
        { caption = kit.Spaced(marauth.language:Get("admin.panel.logs.overview.moderation")), value = logs:FormatCount(categories.moderation or 0), accent = ( categories.moderation or 0 ) > 0 and MARAUTH_COLOR_WARNING or nil },
        { caption = kit.Spaced(marauth.language:Get("admin.panel.logs.overview.online")), value = logs:FormatCount(self.online or 0), accent = ( self.online or 0 ) > 0 and MARAUTH_COLOR_SUCCESS or nil },
    }

    self.layoutWide = nil
    self:InvalidateLayout()
end

--- Counts a record that arrived live into the totals, when it falls inside them.
---@realm client
---@param entry table
function OVERVIEW:CountLive(entry)
    local stats = self.stats
    if ( !istable(stats) or !istable(stats.bins) ) then return end
    if ( stats.person and entry.actorID != stats.person and entry.targetID != stats.person ) then return end

    local index = math.floor(( entry.time - stats.first ) / stats.bin) + 1
    if ( index < 1 or index > #stats.bins ) then return end

    stats.bins[index] = stats.bins[index] + 1
    stats.total = ( stats.total or 0 ) + 1
    stats.categories[entry.category] = ( stats.categories[entry.category] or 0 ) + 1

    self:BuildCells()
end

--- How many stat cells go on one line at a width, spread evenly over as few lines as fit them, so a narrow page never leaves one cell alone on a line.
---@realm client
---@param width number
---@return number perRow
function OVERVIEW:GetCellsPerRow(width)
    local fit = math.Clamp(math.floor(width / ScreenScale(62)), 2, #self.cells)
    local rows = math.ceil(#self.cells / fit)

    return math.ceil(#self.cells / rows)
end

function OVERVIEW:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width

    local perRow = self:GetCellsPerRow(width)
    local rows = math.ceil(#self.cells / perRow)

    self.cellTall = ScreenScale(20)
    self.bandTall = rows * self.cellTall
    self.barsTop = self.bandTall + ScreenScale(13)
    self.barsTall = ScreenScale(22)

    self:SetTall(math.ceil(self.barsTop + self.barsTall + ScreenScale(10)))
end

--- The bar under a local position, if any.
---@realm client
---@param x number
---@param y number
---@return number|nil index
function OVERVIEW:GetBarAt(x, y)
    local stats = self.stats
    if ( !istable(stats) or !istable(stats.bins) or !self.barsTop ) then return nil end
    if ( y < self.barsTop - ScreenScale(2) or y > self.barsTop + self.barsTall + ScreenScale(1) ) then return nil end

    local count = #stats.bins
    local index = math.floor(x / ( self:GetWide() / count )) + 1
    if ( index < 1 or index > count ) then return nil end

    return index
end

function OVERVIEW:OnCursorMoved(x, y)
    local index = self:GetBarAt(x, y)
    if ( index == self.hoverIndex ) then return end

    self.hoverIndex = index
    self:SetCursor(index and "hand" or "arrow")
end

function OVERVIEW:OnCursorExited()
    self.hoverIndex = nil
    self:SetCursor("arrow")
end

function OVERVIEW:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    local index = self:GetBarAt(self:CursorPos())
    if ( !index or !isfunction(self.OnPickBar) ) then return end

    local from = self.stats.first + ( index - 1 ) * self.stats.bin
    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
    self:OnPickBar(from, from + self.stats.bin - 1)
end

--- Called with the period of a picked bar. Override it.
---@realm client
---@param from number
---@param to number
function OVERVIEW:OnPickBar(from, to)
end

function OVERVIEW:Think()
    kit.ApplyReveal(self)

    local stats = self.stats
    if ( !istable(stats) or !istable(stats.bins) ) then return end

    for i = 1, #stats.bins do
        self.hoverFrac[i] = kit.Damp(self.hoverFrac[i] or 0, self.hoverIndex == i and 1 or 0)
    end
end

--- Paints the stat cells, hairlines between them and a rule beneath.
---@realm client
---@param width number
function OVERVIEW:PaintBand(width)
    local perRow = self:GetCellsPerRow(width)
    local cellWide = width / perRow
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)

    for i = 1, #self.cells do
        local cell = self.cells[i]
        local column = ( i - 1 ) % perRow
        local row = math.floor(( i - 1 ) / perRow)
        local x = math.floor(column * cellWide) + ( column > 0 and ScreenScale(5) or 0 )
        local y = row * self.cellTall + slide
        local maxWide = cellWide - ScreenScale(column > 0 and 8 or 4)
        local font = cell.bText and "marauth.kit.strong" or "marauth.kit.title"

        if ( column > 0 ) then
            kit.RuleVertical(math.floor(column * cellWide), row * self.cellTall + ScreenScale(2), self.cellTall - ScreenScale(4), MARAUTH_COLOR_WHITE_10)
        end

        draw.SimpleText(kit.Ellipsize(cell.caption, "marauth.kit.meta", maxWide), "marauth.kit.meta", x, y + ScreenScale(3), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(kit.Ellipsize(cell.value, font, maxWide), font, x, y + ScreenScale(cell.bText and 12.5 or 11.5), cell.accent or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    kit.Rule(0, math.floor(self.bandTall + ScreenScale(2)), width, MARAUTH_COLOR_WHITE_10)
end

--- The line above the bars: a caption on the left, and on the right either the hint or the hovered bar's period and count.
---@realm client
---@param width number
function OVERVIEW:PaintActivityHead(width)
    local y = self.barsTop - ScreenScale(5)
    local stats = self.stats

    draw.SimpleText(kit.Spaced(marauth.language:Get("admin.panel.logs.overview.activity")), "marauth.kit.meta", 0, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local text = marauth.language:Get("admin.panel.logs.bar.hint")
    local color = MARAUTH_COLOR_WHITE_30

    if ( self.hoverIndex and istable(stats) ) then
        local from = stats.first + ( self.hoverIndex - 1 ) * stats.bin
        local count = stats.bins[self.hoverIndex] or 0

        text = marauth.language:GetPlural("admin.panel.logs.bar.range", count, os.date("%H:%M", from), os.date("%H:%M", from + stats.bin), logs:FormatCount(count))
        color = MARAUTH_COLOR_WHITE_80
    end

    draw.SimpleText(text, "marauth.kit.small", width, y, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

--- Paints the bars, each growing from the baseline in turn, the hovered one lit with a wash behind it, and those inside a picked period kept bright.
---@realm client
---@param width number
function OVERVIEW:PaintBars(width)
    local stats = self.stats
    if ( !istable(stats) or !istable(stats.bins) ) then
        kit.Rule(0, math.floor(self.barsTop + self.barsTall), width, MARAUTH_COLOR_WHITE_10)
        return
    end

    local count = #stats.bins
    local slot = width / count
    local gap = math.max(1, math.floor(slot * 0.18))
    local peak = 1

    for i = 1, count do
        peak = math.max(peak, stats.bins[i])
    end

    local bRange = self.rangeFrom != nil or self.rangeTo != nil
    local baseline = self.barsTop + self.barsTall
    local now = RealTime()

    for i = 1, count do
        local x = math.floor(( i - 1 ) * slot)
        local barWide = math.max(1, math.floor(i * slot) - x - gap)
        local value = stats.bins[i]
        local grow = kit.Ease(( now - self.growStart - ( i - 1 ) * BAR_STAGGER ) / BAR_GROW_TIME)
        local tall = value > 0 and math.max(ScreenScale(0.7), self.barsTall * ( value / peak )) or 1
        local hover = self.hoverFrac[i] or 0
        local from = stats.first + ( i - 1 ) * stats.bin
        local bInRange = bRange and ( !self.rangeFrom or from + stats.bin > self.rangeFrom ) and ( !self.rangeTo or from <= self.rangeTo )

        if ( hover > 0.01 ) then
            marauth.render.Draw(0, x, self.barsTop - ScreenScale(1), barWide, self.barsTall + ScreenScale(1), ColorAlpha(MARAUTH_COLOR_WHITE, 14 * hover))
        end

        local alpha = value > 0 and 140 or 28
        if ( bRange ) then
            alpha = bInRange and 235 or ( value > 0 and 60 or 20 )
        end

        alpha = Lerp(hover, alpha, 255)
        tall = math.max(1, math.floor(tall * grow))

        marauth.render.Draw(0, x, math.floor(baseline - tall), barWide, tall, ColorAlpha(MARAUTH_COLOR_WHITE, alpha * math.max(grow, 0.2)))
    end

    local axisY = baseline + ScreenScale(4)
    draw.SimpleText(os.date("%H:%M", stats.first), "marauth.kit.small", 0, axisY, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(marauth.language:Get("admin.panel.logs.axis.now"), "marauth.kit.small", width, axisY, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

function OVERVIEW:Paint(width, height)
    if ( !self.bandTall ) then return end

    self:PaintBand(width)
    self:PaintActivityHead(width)
    self:PaintBars(width)
end

vgui.Register("marauth.admin.logs.overview", OVERVIEW, "Panel")
