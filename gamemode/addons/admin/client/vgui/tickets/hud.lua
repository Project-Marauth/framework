--- The staff ticket board: a quiet column in the top-left corner, for staff on duty, listing every support ticket nobody has claimed and every ticket the local player holds, so the queue and the replies on their own tickets are in view without opening F1.
---
--- It reads the same desk store the Admin section does, which the server keeps current with live updates, so nothing here asks the platform for anything. Off-duty staff resolve as `user` and lose the desk privilege, which is what hides the board; the server re-sends the queue when they come back on duty.
---
--- The board sits below the tutorial tracker when one is shown, and reports its own bottom edge through `GetHUDBottom` and the `GetNotificationsTop` hook, so notifications and any schema column on the left stack under it instead of over it.
---@realm client

local tickets = marauth.admin.tickets
local kit = marauth.kit

tickets.hud = tickets.hud or {}

local hud = tickets.hud
hud.seen = hud.seen or {}
hud.flashes = hud.flashes or {}
hud.reveals = hud.reveals or {}
hud.alpha = hud.alpha or 0
hud.bDirty = true

--- Unclaimed tickets listed before the rest are folded into a count.
local MAX_UNCLAIMED = 4

--- Held tickets listed before the rest are folded into a count.
local MAX_HELD = 3

--- Seconds a ticket may wait on staff before its wait is shown as overdue.
local OVERDUE_AFTER = 900

--- Seconds the marker beside a new ticket or a fresh reply takes to fade.
local FLASH_TIME = 4

--- Seconds a row takes to fade in when it joins the board.
local REVEAL_TIME = 0.35

--- Seconds between two rebuilds when nothing changed, so the ages on the board keep counting.
local REBUILD_INTERVAL = 1

--- How fast the whole board fades in and out.
local FADE_SPEED = 6

local SEPARATOR = "  \xC2\xB7  "

-- Written over by every tinted draw call, so painting the board allocates no colour. Each call hands it straight to the draw function, which reads it before the next tint.
local tintScratch = Color(255, 255, 255, 255)

--- A colour at a new alpha, written into the shared scratch colour rather than a new one.
---@realm client
---@param color Color
---@param alpha number
---@return Color tinted Valid only until the next call.
local function tint(color, alpha)
    tintScratch.r, tintScratch.g, tintScratch.b, tintScratch.a = color.r, color.g, color.b, alpha

    return tintScratch
end

marauth.fonts:Create("marauth.tickets.hud.caption", "DIN Pro Bold", 6)
marauth.fonts:Create("marauth.tickets.hud.subject", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.tickets.hud.meta", "DIN Pro Regular", 7)

marauth.option:Add("tickets.hud", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_TICKETS_DESK,
    category = "@admin.panel.tickets.option.category",
    name = "@admin.panel.tickets.option.name",
})

--- A span of time as the board words it: under a minute, minutes, hours, then days.
---@realm client
---@param seconds number
---@return string span
local function formatSpan(seconds)
    seconds = math.max(0, math.floor(seconds))

    if ( seconds < 60 ) then return marauth.language:Get("admin.panel.tickets.hud.span.under") end
    if ( seconds < 3600 ) then return marauth.language:Get("admin.panel.tickets.hud.span.minutes", math.floor(seconds / 60)) end
    if ( seconds < 86400 ) then return marauth.language:Get("admin.panel.tickets.hud.span.hours", math.floor(seconds / 3600)) end

    return marauth.language:Get("admin.panel.tickets.hud.span.days", math.floor(seconds / 86400))
end

--- Cuts text down to a width, ending it with an ellipsis when anything had to go.
---@realm client
---@param text string
---@param font string
---@param width number
---@return string fitted
local function fitText(text, font, width)
    surface.SetFont(font)
    if ( surface.GetTextSize(text) <= width ) then return text end

    local length = utf8.len(text) or #text

    while ( length > 1 ) do
        length = length - 1

        local candidate = string.TrimRight(kit.Substring(text, length)) .. "..."
        if ( surface.GetTextSize(candidate) <= width ) then return candidate end
    end

    return "..."
end

--- Whether nobody holds a ticket. A JSON null from the platform arrives as a missing key.
---@realm client
---@param summary table
---@return boolean bUnclaimed
local function isUnclaimed(summary)
    return !isstring(summary.assignedToId) or summary.assignedToId == ""
end

--- Whether the requester is on this server right now.
---@realm client
---@param summary table
---@return boolean bHere
local function isRequesterHere(summary)
    if ( !marauth.util:IsSteamID64(summary.openedById) ) then return false end

    return IsValid(player.GetBySteamID64(summary.openedById))
end

--- Orders unclaimed tickets newest first, so a ticket that just came in is always on the board: those waiting on staff, then those waiting on the member.
---@realm client
---@param a table
---@param b table
---@return boolean bBefore
local function sortUnclaimed(a, b)
    local aOpen = a.status == MARAUTH_TICKET_STATUS_OPEN
    local bOpen = b.status == MARAUTH_TICKET_STATUS_OPEN
    if ( aOpen != bOpen ) then return aOpen end

    local aTime = tonumber(a.lastMessageAt) or 0
    local bTime = tonumber(b.lastMessageAt) or 0
    if ( aTime != bTime ) then return aTime > bTime end

    return a.id < b.id
end

--- Orders held tickets by activity: anything with news first, then the most recently active.
---@realm client
---@param a table
---@param b table
---@return boolean bBefore
local function sortHeld(a, b)
    if ( a.bUnread != b.bUnread ) then return a.bUnread end

    local aTime = tonumber(a.summary.lastMessageAt) or 0
    local bTime = tonumber(b.summary.lastMessageAt) or 0
    if ( aTime != bTime ) then return aTime > bTime end

    return a.summary.id < b.summary.id
end

--- Whether the board should be drawn this frame: the option is on, the local player may work the desk (which an off-duty member of staff may not), a superadmin has not hidden the board from staff (whoever may hide it keeps seeing it), the queue is loaded, and nothing is covering the game. Deliberately ignores `ShouldDrawMarauthHUD`, because observer mode hides the player HUD and observing is exactly when staff need the queue. `ShouldDrawTicketHUD(client)` returning false hides it.
---@realm client
---@return boolean bDraw
function tickets:ShouldDrawHUD()
    local client = marauth.client
    if ( !IsValid(client) ) then return false end
    if ( marauth.option:Get("tickets.hud", true) == false ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_TICKETS_DESK) ) then return false end
    if ( self.bBoardHidden and !client:HasPrivilege(MARAUTH_PRIV_TICKETS_BOARD) ) then return false end
    if ( !self.bAvailable or !self.desk.bLoaded or self.desk.denied ) then return false end
    if ( gui.IsGameUIVisible() or client:IsUsingCamera() ) then return false end

    return hook.Run("ShouldDrawTicketHUD", client) != false
end

--- Where the board starts: under the tutorial tracker when one is up, the usual top margin otherwise.
---@realm client
---@return number top
function tickets:GetHUDTop()
    local tutorials = marauth.addon:Get("tutorials")
    local bottom = istable(tutorials) and isfunction(tutorials.GetTutorialHUDBottom) and tutorials:GetTutorialHUDBottom() or 0

    return math.max(ScreenScale(16), bottom > 0 and bottom + ScreenScale(8) or 0)
end

--- The board's lower edge on screen, or 0 while it is hidden, so columns below it can start under it.
---@realm client
---@return number bottom
function tickets:GetHUDBottom()
    local model = hud.model
    if ( !model or model.height <= 0 or hud.alpha <= 0.01 ) then return 0 end

    return self:GetHUDTop() + model.height * hud.alpha
end

--- Builds the meta line of an unclaimed ticket: how long it has waited, who opened it and about what, whether they are here, and how long the conversation is. Segments come in order of importance, so a narrow board drops the least useful ones.
---@realm client
---@param summary table
---@param now number Unix seconds.
---@return table segments `{ { text, color } }`.
function tickets:DescribeUnclaimed(summary, now)
    local segments = {}

    if ( summary.status == MARAUTH_TICKET_STATUS_OPEN ) then
        local waited = now - self:ToSeconds(summary.lastMessageAt)
        segments[#segments + 1] = { text = marauth.language:Get("admin.panel.tickets.hud.waiting", formatSpan(waited)), color = waited >= OVERDUE_AFTER and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_WHITE_70 }
    else
        segments[#segments + 1] = { text = string.lower(self:GetStatusLabel(summary.status, MARAUTH_TICKET_VIEW_STAFF)), color = MARAUTH_COLOR_WHITE_40 }
    end

    segments[#segments + 1] = { text = tostring(summary.openedByName or marauth.language:Get("admin.panel.moderation.unknown")), color = MARAUTH_COLOR_WHITE_60 }
    segments[#segments + 1] = { text = self:GetCategoryName(summary.category), color = MARAUTH_COLOR_WHITE_40 }

    if ( isRequesterHere(summary) ) then
        segments[#segments + 1] = { text = marauth.language:Get("admin.panel.tickets.hud.here"), color = MARAUTH_COLOR_WHITE_60 }
    elseif ( summary.origin == "web" ) then
        segments[#segments + 1] = { text = marauth.language:Get("admin.panel.tickets.hud.website"), color = MARAUTH_COLOR_WHITE_40 }
    end

    local count = tonumber(summary.messageCount) or 0
    if ( count > 1 ) then
        segments[#segments + 1] = { text = marauth.language:GetPlural("admin.panel.tickets.hud.messages", count), color = MARAUTH_COLOR_WHITE_40 }
    end

    return segments
end

--- Builds the meta line of a ticket the local player holds: whether there is news, who it waits on, who spoke last and when, and whether the requester is here.
---@realm client
---@param summary table
---@param bUnread boolean
---@param now number Unix seconds.
---@return table segments `{ { text, color } }`.
function tickets:DescribeHeld(summary, bUnread, now)
    local segments = {}

    if ( bUnread ) then
        segments[#segments + 1] = { text = marauth.language:Get("admin.panel.tickets.hud.newreply"), color = MARAUTH_COLOR_WARNING }
    end

    segments[#segments + 1] = { text = string.lower(self:GetStatusLabel(summary.status, MARAUTH_TICKET_VIEW_STAFF)), color = summary.status == MARAUTH_TICKET_STATUS_OPEN and MARAUTH_COLOR_WHITE_70 or MARAUTH_COLOR_WHITE_40 }

    local author = summary.lastAuthorId == self:GetLocalID() and marauth.language:Get("admin.panel.tickets.hud.you") or tostring(summary.lastAuthorName or summary.openedByName or marauth.language:Get("admin.panel.tickets.hud.someone"))
    local key = ( tonumber(summary.messageCount) or 0 ) <= 1 and "admin.panel.tickets.hud.opened" or "admin.panel.tickets.hud.replied"
    segments[#segments + 1] = { text = marauth.language:Get(key, author, formatSpan(now - self:ToSeconds(summary.lastMessageAt))), color = MARAUTH_COLOR_WHITE_60 }

    if ( isRequesterHere(summary) ) then
        segments[#segments + 1] = { text = marauth.language:Get("admin.panel.tickets.hud.onserver", tostring(summary.openedByName or marauth.language:Get("admin.panel.tickets.hud.they"))), color = MARAUTH_COLOR_WHITE_40 }
    end

    return segments
end

--- Lays a meta line out to a width, keeping whole segments from the front and dropping those that would run past the edge.
---@realm client
---@param segments table
---@param width number
---@return table placed `{ { text, color, x } }`.
local function placeSegments(segments, width)
    surface.SetFont("marauth.tickets.hud.meta")

    local separatorWidth = surface.GetTextSize(SEPARATOR)
    local placed = {}
    local x = 0

    for i = 1, #segments do
        local segment = segments[i]
        local start = i == 1 and 0 or x + separatorWidth
        local text = i == 1 and fitText(segment.text, "marauth.tickets.hud.meta", width) or segment.text
        local textWidth = surface.GetTextSize(text)
        if ( start + textWidth > width ) then break end

        placed[#placed + 1] = { text = text, color = segment.color, x = start, bSeparated = i > 1 }
        x = start + textWidth
    end

    return placed
end

--- Notes a ticket's latest activity, starting its marker when it is new to the board or has moved since the last look. The first build after loading only records, so a fresh queue does not light up all at once.
---@realm client
---@param summary table
---@param stamps table The activity seen in this build, keyed by ticket id.
function tickets:NoteHUDActivity(summary, stamps)
    local stamp = tonumber(summary.lastMessageAt) or 0
    local previous = hud.seen[summary.id]

    stamps[summary.id] = stamp

    if ( !hud.bPrimed ) then return end

    if ( previous == nil ) then
        hud.reveals[summary.id] = RealTime()
    end

    if ( previous == nil or stamp > previous ) then
        hud.flashes[summary.id] = RealTime()
    end
end

--- The short reference a ticket is quoted by.
---@realm client
---@param summary table
---@return string ref
local function getRef(summary)
    return tostring(summary.ref or marauth.language:Get("admin.panel.logs.record.number", string.sub(summary.id, -6)))
end

--- The width of the reference column: the widest reference on the board plus a gap, so every subject starts on the same line.
---@realm client
---@param summaries table The tickets shown.
---@return number width
local function measureRefColumn(summaries)
    surface.SetFont("marauth.tickets.hud.meta")

    local widest = 0

    for _, summary in ipairs(summaries) do
        widest = math.max(widest, surface.GetTextSize(getRef(summary)))
    end

    return widest + ScreenScale(3)
end

--- One row of the board, laid out for its width.
---@realm client
---@param summary table
---@param segments table
---@param width number
---@param refWidth number
---@return table row
local function buildRow(summary, segments, width, refWidth)
    local ref = getRef(summary)

    return {
        id = summary.id,
        ref = ref,
        refWidth = refWidth,
        subject = fitText(tostring(summary.subject or ""), "marauth.tickets.hud.subject", width - refWidth),
        meta = placeSegments(segments, width - refWidth),
    }
end

--- Rebuilds what the board shows from the desk store: the unclaimed section in queue order and the held section by activity, each capped with a count of what did not fit.
---@realm client
function tickets:RebuildHUD()
    hud.bDirty = false
    hud.nextRebuild = RealTime() + REBUILD_INTERVAL

    local me = self:GetLocalID()
    local now = os.time()
    local width = math.min(ScreenScale(150), ScrW() * 0.32)
    local unclaimed, held = {}, {}
    local stamps = {}

    for _, summary in ipairs(self.desk.tickets) do
        if ( summary.status == MARAUTH_TICKET_STATUS_CLOSED ) then continue end

        if ( isUnclaimed(summary) ) then
            unclaimed[#unclaimed + 1] = summary
            self:NoteHUDActivity(summary, stamps)
        elseif ( summary.assignedToId == me ) then
            held[#held + 1] = { summary = summary, bUnread = self:IsUnreadHere(summary, MARAUTH_TICKET_VIEW_STAFF) }
            self:NoteHUDActivity(summary, stamps)
        end
    end

    table.sort(unclaimed, sortUnclaimed)
    table.sort(held, sortHeld)

    local visible = {}

    for i = 1, math.min(#unclaimed, MAX_UNCLAIMED) do
        visible[#visible + 1] = unclaimed[i]
    end

    for i = 1, math.min(#held, MAX_HELD) do
        visible[#visible + 1] = held[i].summary
    end

    local refWidth = measureRefColumn(visible)

    local sections = {}

    if ( unclaimed[1] != nil ) then
        local rows = {}

        for i = 1, math.min(#unclaimed, MAX_UNCLAIMED) do
            rows[i] = buildRow(unclaimed[i], self:DescribeUnclaimed(unclaimed[i], now), width, refWidth)
        end

        sections[#sections + 1] = { title = kit.Spaced(marauth.language:Get("admin.panel.tickets.hud.unclaimed")), count = tostring(#unclaimed), rows = rows, hidden = #unclaimed - #rows }
    end

    if ( held[1] != nil ) then
        local rows = {}
        local unread = 0

        for i = 1, #held do
            if ( held[i].bUnread ) then
                unread = unread + 1
            end
        end

        for i = 1, math.min(#held, MAX_HELD) do
            local entry = held[i]
            rows[i] = buildRow(entry.summary, self:DescribeHeld(entry.summary, entry.bUnread, now), width, refWidth)
        end

        sections[#sections + 1] = { title = kit.Spaced(marauth.language:Get("admin.panel.tickets.hud.yours")), count = tostring(#held), unread = unread, unreadLabel = unread > 0 and kit.Spaced(marauth.language:Get("admin.panel.tickets.hud.unread", unread)) or nil, rows = rows, hidden = #held - #rows }
    end

    for id in pairs(hud.seen) do
        if ( stamps[id] == nil ) then
            hud.flashes[id] = nil
            hud.reveals[id] = nil
        end
    end

    hud.seen = stamps
    hud.bPrimed = true

    if ( sections[1] == nil ) then
        hud.model = hud.model and { sections = hud.model.sections, width = hud.model.width, height = hud.model.height, bEmpty = true } or nil
        return
    end

    for _, section in ipairs(sections) do
        section.moreLabel = section.hidden > 0 and marauth.language:Get("admin.panel.tickets.hud.more", section.hidden) or nil
    end

    local model = { sections = sections, width = width }
    model.height = self:MeasureHUD(model)
    hud.model = model
end

--- The metrics every part of the board is spaced by, worked out for the current resolution.
---@realm client
---@return table metrics
local function getMetrics()
    if ( hud.metrics ) then return hud.metrics end

    hud.metrics = {
        caption = draw.GetFontHeight("marauth.tickets.hud.caption"),
        subject = draw.GetFontHeight("marauth.tickets.hud.subject"),
        meta = draw.GetFontHeight("marauth.tickets.hud.meta"),
        ruleGap = ScreenScale(2),
        rowGap = ScreenScale(3),
        sectionGap = ScreenScale(7),
        lineGap = ScreenScale(0.5),
    }

    return hud.metrics
end

--- How tall a built board stands.
---@realm client
---@param model table
---@return number height
function tickets:MeasureHUD(model)
    local metrics = getMetrics()
    local height = 0

    for i, section in ipairs(model.sections) do
        if ( i > 1 ) then
            height = height + metrics.sectionGap
        end

        height = height + metrics.caption + metrics.ruleGap * 2 + 1
        height = height + #section.rows * ( metrics.subject + metrics.lineGap + metrics.meta + metrics.rowGap )

        if ( section.hidden > 0 ) then
            height = height + metrics.meta + metrics.rowGap
        end
    end

    return height
end

--- Draws a section's caption: the letterspaced title, the count on the right, and a hairline under both.
---@realm client
---@param section table
---@param x number
---@param y number
---@param width number
---@param alpha number
---@param metrics table
---@return number y Where the rows start.
local function drawCaption(section, x, y, width, alpha, metrics)
    draw.SimpleText(section.title, "marauth.tickets.hud.caption", x, y, tint(MARAUTH_COLOR_WHITE_70, 178 * alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local countWidth = draw.SimpleText(section.count, "marauth.tickets.hud.caption", x + width, y, tint(MARAUTH_COLOR_WHITE_60, 153 * alpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

    if ( section.unreadLabel ) then
        draw.SimpleText(section.unreadLabel, "marauth.tickets.hud.caption", x + width - countWidth - ScreenScale(6), y, tint(MARAUTH_COLOR_WARNING, MARAUTH_COLOR_WARNING.a * alpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end

    y = y + metrics.caption + metrics.ruleGap

    marauth.render().Rect(x, y, width, 1):Color(255, 255, 255, 40 * alpha):Draw()

    return y + 1 + metrics.ruleGap
end

--- Draws one ticket: a fading marker on the left when it is new or has moved, the reference and subject, then the meta line.
---@realm client
---@param row table
---@param x number
---@param y number
---@param alpha number
---@param metrics table
---@return number y Where the next row starts.
local function drawRow(row, x, y, alpha, metrics)
    local now = RealTime()
    local revealed = hud.reveals[row.id]
    local rowAlpha = alpha

    if ( revealed ) then
        local frac = math.Clamp(( now - revealed ) / REVEAL_TIME, 0, 1)
        rowAlpha = rowAlpha * frac
        x = x - ScreenScale(4) * ( 1 - frac ) ^ 2
    end

    local flashed = hud.flashes[row.id]
    if ( flashed ) then
        local frac = 1 - math.Clamp(( now - flashed ) / FLASH_TIME, 0, 1)

        if ( frac > 0 ) then
            marauth.render().Rect(x - ScreenScale(3), y, math.max(1, ScreenScale(0.7)), metrics.subject + metrics.lineGap + metrics.meta):Color(255, 255, 255, 220 * frac * rowAlpha):Draw()
        end
    end

    local metaY = y + ( metrics.subject - metrics.meta ) * 0.5
    draw.SimpleText(row.ref, "marauth.tickets.hud.meta", x, metaY, tint(MARAUTH_COLOR_WHITE_40, 102 * rowAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(row.subject, "marauth.tickets.hud.subject", x + row.refWidth, y, tint(MARAUTH_COLOR_WHITE, 230 * rowAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    y = y + metrics.subject + metrics.lineGap

    surface.SetFont("marauth.tickets.hud.meta")
    local separatorWidth = surface.GetTextSize(SEPARATOR)

    for _, segment in ipairs(row.meta) do
        if ( segment.bSeparated ) then
            draw.SimpleText(SEPARATOR, "marauth.tickets.hud.meta", x + row.refWidth + segment.x - separatorWidth, y, tint(MARAUTH_COLOR_WHITE_20, 51 * rowAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        draw.SimpleText(segment.text, "marauth.tickets.hud.meta", x + row.refWidth + segment.x, y, tint(segment.color, segment.color.a * rowAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    return y + metrics.meta + metrics.rowGap
end

--- Paints the board on the framework's `hud` layer over a soft scrim spreading from the screen edge, fading the whole column in and out as tickets come and go.
---@realm client
function tickets:PaintHUD()
    local bDraw = self:ShouldDrawHUD()

    if ( bDraw and ( hud.bDirty or RealTime() >= ( hud.nextRebuild or 0 ) ) ) then
        self:RebuildHUD()
    end

    local model = hud.model
    local target = ( bDraw and model and !model.bEmpty ) and 1 or 0
    hud.alpha = math.Approach(hud.alpha, target, FrameTime() * FADE_SPEED)

    if ( !model or hud.alpha <= 0.01 ) then return end

    local alpha = hud.alpha * hud.alpha * ( 3 - 2 * hud.alpha )
    local metrics = getMetrics()
    local x = ScreenScale(4)
    local y = self:GetHUDTop()
    local width = model.width
    local pad = ScreenScale(6)

    local scrimWidth = x + width + ScreenScale(40)
    local scrimHeight = model.height * 0.5 + pad * 3
    marauth.render.DrawMaterial(0, -scrimWidth, y + model.height * 0.5 - scrimHeight, scrimWidth * 2, scrimHeight * 2, tint(MARAUTH_COLOR_BLACK, 150 * alpha), MARAUTH_MATERIAL_GRADIENT_RADIAL)

    for i, section in ipairs(model.sections) do
        if ( i > 1 ) then
            y = y + metrics.sectionGap
        end

        y = drawCaption(section, x, y, width, alpha, metrics)

        for _, row in ipairs(section.rows) do
            y = drawRow(row, x, y, alpha, metrics)
        end

        if ( section.hidden > 0 ) then
            draw.SimpleText(section.moreLabel, "marauth.tickets.hud.meta", x, y, tint(MARAUTH_COLOR_WHITE_40, 102 * alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            y = y + metrics.meta + metrics.rowGap
        end
    end
end

hook.Add("HUDPaintShaded", "marauth.admin.tickets.hud", function()
    tickets:PaintHUD()
end)

hook.Add("OnTicketsChanged", "marauth.admin.tickets.hud", function(view)
    if ( view != nil and view != MARAUTH_TICKET_VIEW_STAFF ) then return end

    hud.bDirty = true
end)

hook.Add("OnScreenSizeChanged", "marauth.admin.tickets.hud", function()
    hud.bDirty = true
    hud.metrics = nil
end)

hook.Add("GetNotificationsTop", "marauth.admin.tickets.hud", function()
    local bottom = tickets:GetHUDBottom()
    if ( bottom <= 0 ) then return end

    return bottom + ScreenScale(6)
end)
