--- The charts in the Funnels section. One data colour (`MARAUTH_CONFIG_FUNNELS_CHART_COLOR`) marks the subject of each chart and greys carry the context: the cohort, the part lost at a step, other balance versions. Marks are thin with a small rounding at the data end only, gridlines are hairlines, targets and medians are dashed reference lines that carry their name and number, and text is always drawn in text colours, never the data colour. Every chart answers hover with a readout of its exact figures, and the detail pages repeat the figures as text beneath, so nothing depends on colour alone.
---
--- Play time axes are logarithmic, since the time it takes to reach anything worth balancing spreads from minutes to hundreds of hours and a linear axis would crush the early steps into a sliver.
---@realm client

local funnels = marauth.funnels
local kit = marauth.kit

-- Seconds a chart's marks take to grow in when it first appears.
local GROW_TIME = 0.5

-- Candidate ticks for a play time axis, in seconds.
local TIME_TICKS = { 60, 300, 900, 1800, 3600, 7200, 18000, 36000, 90000, 180000, 360000, 900000, 1800000, 3600000 }

-- The shortest play time an axis shows; anything below sits at this edge, since a log scale has no zero.
local TIME_FLOOR = 60

-- Candidate gaps between the percentage ticks of a curve, as fractions. The smallest that needs no more than `SHARE_TICKS` steps is used, so every tick is a whole percentage.
local SHARE_STEPS = { 0.01, 0.02, 0.05, 0.1, 0.2, 0.25 }
local SHARE_TICKS = 5

-- Fonts a stat tile's value tries in turn, largest first, before it is cut short.
local TILE_FONTS = { "marauth.kit.title", "marauth.kit.strong" }

--- The chart's data colour.
---@realm client
---@param alpha? number
---@return Color
local function series(alpha)
    local color = IsColor(MARAUTH_CONFIG_FUNNELS_CHART_COLOR) and MARAUTH_CONFIG_FUNNELS_CHART_COLOR or Color(51, 140, 237)
    if ( alpha ) then return ColorAlpha(color, alpha) end

    return color
end

--- The background the charts sit on.
---@realm client
---@return Color
local function surfaceColor()
    return IsColor(MARAUTH_CONFIG_FUNNELS_CHART_SURFACE) and MARAUTH_CONFIG_FUNNELS_CHART_SURFACE or Color(18, 18, 20)
end

--- A play time as an axis tick: minutes under an hour, whole hours above.
---@realm client
---@param seconds number
---@return string
local function tickLabel(seconds)
    if ( seconds < 3600 ) then return marauth.language:Get("funnels.time.minutes", math.Round(seconds / 60)) end

    return marauth.language:Get("funnels.time.hours", string.Comma(math.Round(seconds / 3600)))
end

--- Builds a logarithmic play time axis that covers every value given, with room either side and clean ticks.
---@realm client
---@param values table Seconds.
---@return table axis `{ lo, hi, ticks, Map(seconds, x, wide) }`
local function timeAxis(values)
    local lo, hi = math.huge, 0

    for i = 1, #values do
        local value = tonumber(values[i])
        if ( value ) then
            value = math.max(TIME_FLOOR, value)
            lo = math.min(lo, value)
            hi = math.max(hi, value)
        end
    end

    if ( hi <= 0 ) then lo, hi = 3600, 36000 end

    lo = math.max(TIME_FLOOR, lo / 1.4)
    hi = hi * 1.4

    if ( hi / lo < 6 ) then
        local middle = math.sqrt(lo * hi)
        lo = math.max(TIME_FLOOR, middle / math.sqrt(6))
        hi = lo * 6
    end

    local ticks = {}
    for i = 1, #TIME_TICKS do
        if ( TIME_TICKS[i] >= lo and TIME_TICKS[i] <= hi ) then
            ticks[#ticks + 1] = TIME_TICKS[i]
        end
    end

    if ( #ticks > 6 ) then
        local thinned = {}
        for i = 1, #ticks, 2 do
            thinned[#thinned + 1] = ticks[i]
        end
        ticks = thinned
    end

    local logLo, logHi = math.log(lo), math.log(hi)

    return {
        lo = lo,
        hi = hi,
        ticks = ticks,
        Map = function(_, seconds, x, wide)
            local value = math.Clamp(math.max(TIME_FLOOR, tonumber(seconds) or TIME_FLOOR), lo, hi)
            return x + wide * ( math.log(value) - logLo ) / ( logHi - logLo )
        end,
        Unmap = function(_, position, x, wide)
            local frac = math.Clamp(( position - x ) / wide, 0, 1)
            return math.exp(logLo + ( logHi - logLo ) * frac)
        end,
    }
end

--- Draws a line of a given thickness as a filled quad, since the engine's lines are one pixel.
---@realm client
local function thickLine(x1, y1, x2, y2, thickness, color)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if ( length <= 0 ) then return end

    local nx, ny = -dy / length * thickness / 2, dx / length * thickness / 2

    draw.NoTexture()
    surface.SetDrawColor(color)
    surface.DrawPoly({
        { x = x1 + nx, y = y1 + ny },
        { x = x2 + nx, y = y2 + ny },
        { x = x2 - nx, y = y2 - ny },
        { x = x1 - nx, y = y1 - ny },
    })
end

--- A dashed vertical reference line.
---@realm client
local function dashedVertical(x, top, bottom, color)
    local on, off = math.max(3, ScreenScale(2)), math.max(2, ScreenScale(1.3))
    local width = math.max(1, math.Round(ScreenScale(0.5)))

    surface.SetDrawColor(color)

    local y = top
    while ( y < bottom ) do
        surface.DrawRect(math.floor(x - width / 2), y, width, math.min(on, bottom - y))
        y = y + on + off
    end
end

--- Draws a readout box beside the cursor, kept inside the chart.
---@realm client
---@param width number Chart width.
---@param height number Chart height.
---@param cx number Cursor x.
---@param cy number Cursor y.
---@param lines table First line is the heading.
local function drawReadout(width, height, cx, cy, lines)
    local font = "marauth.kit.small"
    local pad = ScreenScale(3)
    local lineTall = draw.GetFontHeight(font)
    local wide = 0

    for i = 1, #lines do
        wide = math.max(wide, kit.TextSize(lines[i], font))
    end

    local boxWide, boxTall = wide + pad * 2, lineTall * #lines + pad * 2
    local x = cx + pad * 2
    if ( x + boxWide > width ) then x = cx - boxWide - pad * 2 end

    x = math.Clamp(x, 0, math.max(0, width - boxWide))
    local y = math.Clamp(cy - boxTall / 2, 0, math.max(0, height - boxTall))

    surface.SetDrawColor(14, 14, 16, 245)
    surface.DrawRect(x, y, boxWide, boxTall)
    surface.SetDrawColor(MARAUTH_COLOR_WHITE_10)
    surface.DrawOutlinedRect(x, y, boxWide, boxTall)

    for i = 1, #lines do
        draw.SimpleText(lines[i], font, x + pad, y + pad + ( i - 1 ) * lineTall, i == 1 and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_70)
    end
end

--- The shared base: reveal with the page, grow once on first show, hover state.
---@class marauth.funnels.chart : Panel
local BASE = {}

function BASE:Init()
    self:SetMouseInputEnabled(true)
    self:SetCursor("arrow")
    self.growStart = nil
end

--- How far the marks have grown in, from 0 to 1. A chart rebuilt in place by a refresh shows at full size straight away.
---@realm client
---@return number frac
function BASE:GetGrowth()
    if ( !self.growStart ) then
        self.growStart = self.bKitRevealed and ( RealTime() - GROW_TIME ) or RealTime()
    end

    return kit.Ease(math.Clamp(( RealTime() - self.growStart ) / GROW_TIME, 0, 1))
end

function BASE:Think()
    kit.ApplyReveal(self)
end

vgui.Register("marauth.funnels.chart", BASE, "Panel")

-- ---------------------------------------------------------------------------
-- Stat tiles
-- ---------------------------------------------------------------------------

---@class marauth.funnels.chart.tiles : marauth.funnels.chart
--- A row of headline figures: a letterspaced caption, the value large, and a quiet line under it. Cells spread evenly and wrap onto a second line when the pane is narrow.
local TILES = {}

function TILES:Init()
    self.cells = {}
    self:SetMouseInputEnabled(false)
end

--- Binds the cells, each `{ caption, value, sub?, color? }`. `color` is a status colour for a value that is a verdict, which always comes with words.
---@realm client
---@param cells table
function TILES:SetCells(cells)
    self.cells = cells
    self:InvalidateLayout(true)
end

function TILES:GetPerRow(width)
    local fit = math.Clamp(math.floor(width / ScreenScale(58)), 1, math.max(1, #self.cells))
    local rows = math.ceil(#self.cells / fit)

    return math.ceil(#self.cells / rows)
end

function TILES:PerformLayout(width)
    local rows = math.ceil(#self.cells / self:GetPerRow(width))
    local tall = rows * ScreenScale(26)

    if ( self:GetTall() != tall ) then
        self:SetTall(tall)
    end
end

function TILES:Paint(width, height)
    local perRow = self:GetPerRow(width)
    local cellWide = width / perRow
    local cellTall = ScreenScale(26)
    local pad = ScreenScale(4)

    for i = 1, #self.cells do
        local cell = self.cells[i]
        local column = ( i - 1 ) % perRow
        local row = math.floor(( i - 1 ) / perRow)
        local x, y = column * cellWide, row * cellTall

        surface.SetDrawColor(MARAUTH_COLOR_WHITE_05)
        surface.DrawRect(x + ( column > 0 and 1 or 0 ), y, cellWide - ( column > 0 and 1 or 0 ) - 1, cellTall - ScreenScale(1.5))

        local inner = cellWide - pad * 2
        draw.SimpleText(kit.Ellipsize(kit.Spaced(cell.caption), "marauth.kit.meta", inner), "marauth.kit.meta", x + pad, y + pad, MARAUTH_COLOR_WHITE_40)
        local font = TILE_FONTS[#TILE_FONTS]
        for f = 1, #TILE_FONTS do
            if ( kit.TextSize(cell.value, TILE_FONTS[f]) <= inner ) then
                font = TILE_FONTS[f]
                break
            end
        end

        draw.SimpleText(kit.Ellipsize(cell.value, font, inner), font, x + pad, y + cellTall * 0.47, cell.color or MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if ( cell.sub ) then
            draw.SimpleText(kit.Ellipsize(cell.sub, "marauth.kit.small", inner), "marauth.kit.small", x + pad, y + cellTall - pad - ScreenScale(1.5), MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        end
    end
end

vgui.Register("marauth.funnels.chart.tiles", TILES, "marauth.funnels.chart")

-- ---------------------------------------------------------------------------
-- Funnel steps
-- ---------------------------------------------------------------------------

---@class marauth.funnels.chart.steps : marauth.funnels.chart
--- Where a cohort drops off. One row per step on one shared baseline: a faint track for the whole cohort, a grey ghost out to how many reached the step before, and the data colour out to how many reached this one, so the grey left showing is exactly who was lost at the step. The count and share sit at the bar's tip; the loss is written above it, the largest loss marked.
local STEPS = {}

--- Binds the funnel.
---@realm client
---@param data table `{ total, rows = { { label, reached, previous, any, waiting, subject } } }`
function STEPS:SetData(data)
    self.data = data
    self.biggest = nil

    local worst = 0
    for i = 1, #data.rows do
        local row = data.rows[i]
        local lost = row.previous - row.reached
        if ( i > 1 and lost > worst ) then
            worst = lost
            self.biggest = i
        end
    end

    self:SetTall(self:GetRowTall() * ( #data.rows + 1 ) + ScreenScale(2))
end

function STEPS:GetRowTall()
    return draw.GetFontHeight("marauth.kit.small") + ScreenScale(6.5) + ScreenScale(4)
end

--- The rows drawn, the cohort first.
---@realm client
---@return table rows
function STEPS:GetRows()
    local data = self.data
    local rows = { { label = marauth.language:Get("funnels.chart.cohort"), reached = data.total, previous = data.total, bCohort = true } }

    for i = 1, #data.rows do
        rows[#rows + 1] = data.rows[i]
    end

    return rows
end

function STEPS:Paint(width, height)
    if ( !self.data ) then return end

    local grow = self:GetGrowth()
    local total = math.max(1, self.data.total)
    local rows = self:GetRows()
    local rowTall = self:GetRowTall()
    local labelTall = draw.GetFontHeight("marauth.kit.small")
    local barTall = math.min(24, math.max(6, ScreenScale(5)))
    local valueWide = kit.TextSize(marauth.language:Get("funnels.chart.tip", "99,999", 100), "marauth.kit.small") + ScreenScale(4)
    local trackWide = math.max(10, width - valueWide)
    local radius = math.max(2, math.floor(ScreenScale(1.2)))
    local hovered = self:IsHovered() and math.floor(select(2, self:CursorPos()) / rowTall) + 1 or nil

    self.hoveredRow = rows[hovered] and hovered or nil

    for i = 1, #rows do
        local row = rows[i]
        local y = ( i - 1 ) * rowTall
        local barY = y + labelTall + ScreenScale(1.5)
        local bHovered = self.hoveredRow == i

        local label = row.bCohort and row.label or ( ( i - 1 ) .. "  " .. row.label )
        draw.SimpleText(kit.Ellipsize(label, "marauth.kit.small", trackWide * 0.6), "marauth.kit.small", 0, y, bHovered and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_70)

        if ( !row.bCohort ) then
            local lost = row.previous - row.reached
            local share = row.previous > 0 and math.Round(lost / row.previous * 100) or 0
            local text = marauth.language:Get("funnels.chart.lost", string.Comma(lost), share)
            local color = MARAUTH_COLOR_WHITE_40

            if ( self.biggest == i - 1 and lost > 0 ) then
                text = marauth.language:Get("funnels.chart.lost.biggest", string.Comma(lost), share)
                color = MARAUTH_COLOR_WARNING
            end

            draw.SimpleText(text, "marauth.kit.small", trackWide, y, color, TEXT_ALIGN_RIGHT)
        end

        surface.SetDrawColor(MARAUTH_COLOR_WHITE_05)
        surface.DrawRect(0, barY, trackWide, barTall)

        local previousWide = math.floor(trackWide * row.previous / total * grow)
        if ( previousWide > 0 and !row.bCohort ) then
            marauth.render.Draw(radius, 0, barY, previousWide, barTall, MARAUTH_COLOR_WHITE_10, marauth.render.NO_TL + marauth.render.NO_BL)
        end

        local reachedWide = math.floor(trackWide * row.reached / total * grow)
        if ( reachedWide > 0 ) then
            local color = row.bCohort and MARAUTH_COLOR_WHITE_30 or series(bHovered and 255 or 225)
            marauth.render.Draw(math.min(radius, reachedWide / 2), 0, barY, reachedWide, barTall, color, marauth.render.NO_TL + marauth.render.NO_BL)
        end

        local tip = marauth.language:Get("funnels.chart.tip", string.Comma(row.reached), math.Round(row.reached / total * 100))
        draw.SimpleText(tip, "marauth.kit.small", reachedWide + ScreenScale(2), barY + barTall / 2, MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local axisY = #rows * rowTall
    surface.SetDrawColor(MARAUTH_COLOR_WHITE_10)
    surface.DrawRect(0, 0, 1, axisY - ScreenScale(2))
end

function STEPS:PaintOver(width, height)
    local index = self.hoveredRow
    if ( !index or !self.data ) then return end

    local row = self:GetRows()[index]
    local total = math.max(1, self.data.total)
    local lines = { row.label, marauth.language:Get("funnels.chart.read.reached", string.Comma(row.reached), string.Comma(self.data.total), math.Round(row.reached / total * 100)) }

    if ( !row.bCohort ) then
        lines[#lines + 1] = marauth.language:Get("funnels.chart.read.kept", row.previous > 0 and math.Round(row.reached / row.previous * 100) or 0)

        local waiting = row.waiting
        if ( waiting ) then
            if ( row.subject == MARAUTH_FUNNELS_SUBJECT_ACCOUNT ) then
                lines[#lines + 1] = marauth.language:Get("funnels.chart.read.waiting.account", waiting.active, waiting.stalled)
            else
                lines[#lines + 1] = marauth.language:Get("funnels.chart.read.waiting", waiting.active, waiting.stalled, waiting.gone)
            end
        end

        if ( row.any and row.any > row.reached ) then
            lines[#lines + 1] = marauth.language:Get("funnels.chart.read.any", string.Comma(row.any))
        end
    end

    local cx, cy = self:CursorPos()
    drawReadout(width, height, cx, cy, lines)
end

vgui.Register("marauth.funnels.chart.steps", STEPS, "marauth.funnels.chart")

-- ---------------------------------------------------------------------------
-- Play time ranges
-- ---------------------------------------------------------------------------

---@class marauth.funnels.chart.ranges : marauth.funnels.chart
--- How long something took, one row per step or per balance version, on one shared play time axis: a hairline from fastest to slowest, a bar over the middle half and a dot at the median, with the median written after the row. A target is a dashed tick on its row. Rows that are context rather than the subject (other balance versions) draw in grey.
local RANGES = {}

--- Binds the rows.
---@realm client
---@param rows table `{ { label, summary, target?, bMuted? } }`; `summary` as built by `marauth.funnels:Summarise`, `target` in seconds.
function RANGES:SetData(rows)
    self.rows = rows

    local values = {}
    for i = 1, #rows do
        local summary = rows[i].summary
        if ( summary and summary.n > 0 ) then
            values[#values + 1] = summary.min
            values[#values + 1] = summary.max
        end

        if ( rows[i].target ) then
            values[#values + 1] = rows[i].target
        end
    end

    self.axis = timeAxis(values)
    self:SetTall(self:GetRowTall() * #rows + ScreenScale(12))
end

function RANGES:GetRowTall()
    return math.max(ScreenScale(11), draw.GetFontHeight("marauth.kit.small") + ScreenScale(4))
end

--- The plot's left edge and width: labels take up to a third of the pane.
---@realm client
---@param width number
---@return number x
---@return number wide
function RANGES:GetPlot(width)
    local labelWide = 0
    for i = 1, #self.rows do
        labelWide = math.max(labelWide, kit.TextSize(self.rows[i].label, "marauth.kit.small"))
    end

    labelWide = math.min(labelWide + ScreenScale(4), width * 0.34)

    local medianWide = kit.TextSize("888h 88m", "marauth.kit.small") + ScreenScale(3)

    return labelWide, math.max(10, width - labelWide - medianWide)
end

function RANGES:Paint(width, height)
    if ( !self.rows ) then return end

    local axis = self.axis
    local grow = self:GetGrowth()
    local plotX, plotWide = self:GetPlot(width)
    local rowTall = self:GetRowTall()
    local plotBottom = #self.rows * rowTall
    local dotRadius = math.max(4, math.floor(ScreenScale(2)))
    local barTall = math.max(4, math.floor(ScreenScale(3)))
    local _, cy = self:CursorPos()
    local hovered = self:IsHovered() and math.floor(cy / rowTall) + 1 or nil

    self.hoveredRow = self.rows[hovered] and hovered or nil

    for i = 1, #axis.ticks do
        local x = math.floor(axis:Map(axis.ticks[i], plotX, plotWide))
        surface.SetDrawColor(MARAUTH_COLOR_WHITE_05)
        surface.DrawRect(x, 0, 1, plotBottom)
        draw.SimpleText(tickLabel(axis.ticks[i]), "marauth.kit.small", x, plotBottom + ScreenScale(1.5), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER)
    end

    surface.SetDrawColor(MARAUTH_COLOR_WHITE_10)
    surface.DrawRect(plotX, plotBottom, plotWide, 1)

    for i = 1, #self.rows do
        local row = self.rows[i]
        local summary = row.summary
        local centre = math.floor(( i - 1 ) * rowTall + rowTall / 2)
        local bHovered = self.hoveredRow == i
        local labelColor = bHovered and MARAUTH_COLOR_WHITE or ( row.bMuted and MARAUTH_COLOR_WHITE_50 or MARAUTH_COLOR_WHITE_70 )

        draw.SimpleText(kit.Ellipsize(row.label, "marauth.kit.small", plotX - ScreenScale(3)), "marauth.kit.small", 0, centre, labelColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        if ( row.target ) then
            local x = axis:Map(row.target, plotX, plotWide)
            dashedVertical(x, centre - rowTall * 0.42, centre + rowTall * 0.42, MARAUTH_COLOR_WHITE_50)
        end

        if ( !summary or summary.n == 0 ) then
            draw.SimpleText(marauth.language:Get("funnels.chart.nobody"), "marauth.kit.small", plotX, centre, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            continue
        end

        local function at(seconds)
            local target = axis:Map(seconds, plotX, plotWide)
            return plotX + ( target - plotX ) * grow
        end

        local minX, maxX = at(summary.min), at(summary.max)
        local lowX, highX = at(summary.p25), at(summary.p75)
        local medianX = at(summary.median)
        local color = row.bMuted and ( bHovered and MARAUTH_COLOR_WHITE_50 or MARAUTH_COLOR_WHITE_30 ) or series(bHovered and 255 or 230)

        surface.SetDrawColor(row.bMuted and MARAUTH_COLOR_WHITE_20 or series(110))
        surface.DrawRect(math.floor(minX), centre, math.max(1, math.floor(maxX - minX)), 1)

        local barWide = math.max(2, highX - lowX)
        marauth.render.Draw(math.min(barTall / 2, barWide / 2), math.floor(lowX), centre - barTall / 2, math.floor(barWide), barTall, row.bMuted and MARAUTH_COLOR_WHITE_20 or series(150))

        marauth.render.DrawCircle(medianX, centre + 0.5, dotRadius * 2 + 4, surfaceColor())
        marauth.render.DrawCircle(medianX, centre + 0.5, dotRadius * 2, color)

        draw.SimpleText(funnels:FormatPlayTime(summary.median), "marauth.kit.small", plotX + plotWide + ScreenScale(3), centre, row.bMuted and MARAUTH_COLOR_WHITE_50 or MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

function RANGES:PaintOver(width, height)
    local index = self.hoveredRow
    if ( !index ) then return end

    local row = self.rows[index]
    local summary = row.summary
    local lines = { row.label }

    if ( summary and summary.n > 0 ) then
        lines[#lines + 1] = marauth.language:Get("funnels.chart.read.median", funnels:FormatPlayTime(summary.median), string.Comma(summary.n))
        lines[#lines + 1] = marauth.language:Get("funnels.chart.read.middle", funnels:FormatPlayTime(summary.p25), funnels:FormatPlayTime(summary.p75))
        lines[#lines + 1] = marauth.language:Get("funnels.chart.read.extremes", funnels:FormatPlayTime(summary.min), funnels:FormatPlayTime(summary.max))
    else
        lines[#lines + 1] = marauth.language:Get("funnels.chart.nobody")
    end

    if ( row.target ) then
        lines[#lines + 1] = marauth.language:Get("funnels.chart.read.target", funnels:FormatPlayTime(row.target))
    end

    local cx, cy = self:CursorPos()
    drawReadout(width, height, cx, cy, lines)
end

vgui.Register("marauth.funnels.chart.ranges", RANGES, "marauth.funnels.chart")

-- ---------------------------------------------------------------------------
-- Cumulative curve
-- ---------------------------------------------------------------------------

---@class marauth.funnels.chart.curve : marauth.funnels.chart
--- What share of the cohort had a milestone by each number of hours played: a line over a light wash, on a play time axis, with the median as a dashed reference line. A steep rise means most people get there at about the same time; a long tail means a few take far longer. Hovering walks a crosshair along the line.
local CURVE = {}

--- Binds the curve.
---@realm client
---@param data table `{ points, n, total, median }`; `points` are the play times at each twentieth of those who reached it, ascending.
function CURVE:SetData(data)
    self.data = data
    self.axis = timeAxis({ data.points[1], data.points[#data.points] })

    local top = data.total > 0 and data.n / data.total or 1
    top = math.Clamp(top, 0.01, 1)
    self.yStep = SHARE_STEPS[#SHARE_STEPS]

    for i = 1, #SHARE_STEPS do
        if ( math.ceil(top / SHARE_STEPS[i] - 1e-9) <= SHARE_TICKS ) then
            self.yStep = SHARE_STEPS[i]
            break
        end
    end

    self.yTicks = math.ceil(top / self.yStep - 1e-9)
    self.yMax = self.yTicks * self.yStep

    self:SetTall(ScreenScale(72))
end

--- The plot's frame inside the panel.
---@realm client
---@param width number
---@param height number
---@return number x
---@return number y
---@return number wide
---@return number tall
function CURVE:GetPlot(width, height)
    local left = kit.TextSize("100%", "marauth.kit.small") + ScreenScale(3)
    local bottom = draw.GetFontHeight("marauth.kit.small") + ScreenScale(2)
    local top = draw.GetFontHeight("marauth.kit.small") + ScreenScale(1)

    return left, top, width - left - ScreenScale(2), height - bottom - top
end

--- The share of the cohort that had it by a play time, read off the line.
---@realm client
---@param seconds number
---@return number share In [0, 1].
function CURVE:ShareAt(seconds)
    local points = self.data.points
    local count = #points
    if ( count == 0 or seconds < points[1] ) then return 0 end

    local scale = self.data.total > 0 and self.data.n / self.data.total or 1

    for i = 2, count do
        if ( seconds < points[i] ) then
            local span = points[i] - points[i - 1]
            local frac = span > 0 and ( seconds - points[i - 1] ) / span or 1
            return ( ( i - 2 ) + frac ) / ( count - 1 ) * scale
        end
    end

    return scale
end

function CURVE:Paint(width, height)
    if ( !self.data or #self.data.points < 2 ) then return end

    local axis = self.axis
    local grow = self:GetGrowth()
    local x, y, wide, tall = self:GetPlot(width, height)
    local points = self.data.points
    local scale = ( self.data.total > 0 and self.data.n / self.data.total or 1 ) * grow
    local bottom = y + tall

    for step = 0, self.yTicks do
        local share = self.yStep * step
        local lineY = math.floor(bottom - tall * share / self.yMax)

        surface.SetDrawColor(step == 0 and MARAUTH_COLOR_WHITE_10 or MARAUTH_COLOR_WHITE_05)
        surface.DrawRect(x, lineY, wide, 1)
        draw.SimpleText(math.Round(share * 100) .. "%", "marauth.kit.small", x - ScreenScale(2), lineY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    for i = 1, #axis.ticks do
        local tickX = math.floor(axis:Map(axis.ticks[i], x, wide))
        draw.SimpleText(tickLabel(axis.ticks[i]), "marauth.kit.small", tickX, bottom + ScreenScale(1.5), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER)
    end

    local coords = {}
    for i = 1, #points do
        coords[i] = {
            x = axis:Map(points[i], x, wide),
            y = bottom - tall * ( ( i - 1 ) / ( #points - 1 ) * scale ) / self.yMax,
        }
    end

    draw.NoTexture()
    surface.SetDrawColor(series(26))
    for i = 2, #coords do
        local a, b = coords[i - 1], coords[i]
        if ( b.x - a.x >= 0.5 ) then
            surface.DrawPoly({ { x = a.x, y = a.y }, { x = b.x, y = b.y }, { x = b.x, y = bottom }, { x = a.x, y = bottom } })
        end
    end

    for i = 2, #coords do
        thickLine(coords[i - 1].x, coords[i - 1].y, coords[i].x, coords[i].y, 2, series())
    end

    local medianX = axis:Map(self.data.median, x, wide)
    dashedVertical(medianX, y, bottom, MARAUTH_COLOR_WHITE_50)
    draw.SimpleText(marauth.language:Get("funnels.chart.median", funnels:FormatPlayTime(self.data.median)), "marauth.kit.small", medianX + ScreenScale(1.5), y - ScreenScale(1), MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

    local last = coords[#coords]
    marauth.render.DrawCircle(last.x, last.y, math.max(8, ScreenScale(3)) + 4, surfaceColor())
    marauth.render.DrawCircle(last.x, last.y, math.max(8, ScreenScale(3)), series())
end

function CURVE:PaintOver(width, height)
    if ( !self.data or #self.data.points < 2 or !self:IsHovered() ) then return end

    local x, y, wide, tall = self:GetPlot(width, height)
    local cx, cy = self:CursorPos()
    if ( cx < x or cx > x + wide ) then return end

    local seconds = self.axis:Unmap(cx, x, wide)
    local share = self:ShareAt(seconds)
    local pointY = y + tall - tall * share / self.yMax

    surface.SetDrawColor(MARAUTH_COLOR_WHITE_30)
    surface.DrawRect(math.floor(cx), y, 1, tall)
    marauth.render.DrawCircle(cx, pointY, math.max(8, ScreenScale(3)) + 4, surfaceColor())
    marauth.render.DrawCircle(cx, pointY, math.max(8, ScreenScale(3)), series())

    drawReadout(width, height, cx, cy, {
        marauth.language:Get("funnels.chart.read.by", funnels:FormatPlayTime(seconds)),
        marauth.language:Get("funnels.chart.read.share", math.Round(share * 100), string.Comma(math.Round(share * self.data.total)), string.Comma(self.data.total)),
    })
end

vgui.Register("marauth.funnels.chart.curve", CURVE, "marauth.funnels.chart")

-- ---------------------------------------------------------------------------
-- Brackets
-- ---------------------------------------------------------------------------

---@class marauth.funnels.chart.columns : marauth.funnels.chart
--- How many fall in each play time bracket: one column each in the data colour, rounded at the top only, the count on its cap and the bracket under it.
local COLUMNS = {}

--- Binds the columns.
---@realm client
---@param bars table `{ { label, value, name? } }`; `label` sits under the column, `name` is the fuller line the hover readout leads with.
function COLUMNS:SetData(bars)
    self.bars = bars
    self.total = 0
    self.most = 0

    for i = 1, #bars do
        self.total = self.total + bars[i].value
        self.most = math.max(self.most, bars[i].value)
    end

    self:SetTall(ScreenScale(56))
end

function COLUMNS:Paint(width, height)
    if ( !self.bars or #self.bars == 0 ) then return end

    local grow = self:GetGrowth()
    local font = "marauth.kit.small"
    local fontTall = draw.GetFontHeight(font)
    local top = fontTall + ScreenScale(1)
    local bottom = height - fontTall - ScreenScale(2)
    local slot = width / #self.bars
    local columnWide = math.min(24, math.max(6, slot * 0.5))
    local radius = math.max(2, math.floor(ScreenScale(1.2)))
    local cx = self:IsHovered() and select(1, self:CursorPos()) or nil

    self.hoveredBar = cx and math.Clamp(math.floor(cx / slot) + 1, 1, #self.bars) or nil

    surface.SetDrawColor(MARAUTH_COLOR_WHITE_10)
    surface.DrawRect(0, bottom, width, 1)

    for i = 1, #self.bars do
        local bar = self.bars[i]
        local centre = ( i - 0.5 ) * slot
        local columnTall = self.most > 0 and ( bottom - top ) * bar.value / self.most * grow or 0
        local bHovered = self.hoveredBar == i

        if ( columnTall >= 1 ) then
            marauth.render.Draw(math.min(radius, columnTall / 2), math.floor(centre - columnWide / 2), bottom - columnTall, columnWide, columnTall, series(bHovered and 255 or 225), marauth.render.NO_BL + marauth.render.NO_BR)
        end

        draw.SimpleText(string.Comma(bar.value), font, centre, bottom - columnTall - ScreenScale(1), bar.value > 0 and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        draw.SimpleText(kit.Ellipsize(bar.label, font, slot - ScreenScale(1)), font, centre, bottom + ScreenScale(1.5), bHovered and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_CENTER)
    end
end

function COLUMNS:PaintOver(width, height)
    local index = self.hoveredBar
    if ( !index ) then return end

    local bar = self.bars[index]
    local cx, cy = self:CursorPos()

    drawReadout(width, height, cx, cy, {
        bar.name or bar.label,
        marauth.language:Get("funnels.chart.read.bracket", string.Comma(bar.value), self.total > 0 and math.Round(bar.value / self.total * 100) or 0),
    })
end

vgui.Register("marauth.funnels.chart.columns", COLUMNS, "marauth.funnels.chart")

--- Docks a chart on a page, sized and stamped into the page's reveal cascade.
---@realm client
---@param page Panel
---@param class string A `marauth.funnels.chart.*` class.
---@return Panel chart
function funnels:AddChart(page, class)
    local chart = page:Add(class)
    chart:Dock(TOP)
    chart:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    kit.Stamp(page, chart)

    return chart
end
