--- The Logs feed, after the platform's record list: one row per record under a heading for each day, newest first, each opening in place to show its facts, the ways to follow it up and the data it was built from. Rows that arrive live slide in with a brief wash, and the bar above the feed sticks to the top of the page while it scrolls.
---@realm client

local logs = marauth.admin.logs
local kit = marauth.kit

--- Seconds a live row stays washed after it arrives.
local FRESH_TIME = 2.4

--- Seconds a live row takes to slide into place.
local ENTER_TIME = 0.35

--- Rows of a first page that join the reveal cascade; the rest are simply there.
local ENTERING_ROWS = 14

--- Width below which a row drops its event type column.
local NARROW_UNITS = 230

---@class marauth.admin.logs.fact : Panel
--- One fact in a record's detail: a letterspaced caption over its value.
local FACT = {}

function FACT:Init()
    self:SetMouseInputEnabled(false)
    self:SetTall(ScreenScale(15))
end

--- Binds the caption and the value.
---@realm client
---@param caption string
---@param value string
---@param color? Color
function FACT:SetInfo(caption, value, color)
    self.spacedCaption = kit.Spaced(caption)
    self.value = tostring(value or "")
    self.color = IsColor(color) and color or MARAUTH_COLOR_WHITE_80
end

function FACT:Paint(width, height)
    draw.SimpleText(kit.Ellipsize(self.spacedCaption or "", "marauth.kit.meta", width - ScreenScale(2)), "marauth.kit.meta", 0, ScreenScale(2), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(kit.Ellipsize(self.value or "", "marauth.kit.body", width - ScreenScale(2)), "marauth.kit.body", 0, ScreenScale(9.5), self.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.logs.fact", FACT, "Panel")

---@class marauth.admin.logs.day : Panel
--- The heading over one day of records: the date, letterspaced, with a rule running out to the right.
local DAY = {}

function DAY:Init()
    self:SetMouseInputEnabled(false)
    self:SetTall(ScreenScale(13))
end

--- Binds the day the heading names.
---@realm client
---@param time number Any time on that day.
function DAY:SetDay(time)
    self.spacedDay = kit.Spaced(logs:FormatDay(time))
end

function DAY:Think()
    kit.ApplyReveal(self)
end

function DAY:Paint(width, height)
    if ( !self.spacedDay ) then return end

    local y = math.floor(height * 0.55)
    local textWide = kit.TextSize(self.spacedDay, "marauth.kit.meta")

    draw.SimpleText(self.spacedDay, "marauth.kit.meta", 0, y, MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    kit.Rule(textWide + ScreenScale(4), y, width - textWide - ScreenScale(4), MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.admin.logs.day", DAY, "Panel")

---@class marauth.admin.logs.row : Panel
--- One record: chevron, time of day, event type and the record's sentence on one line, opening in place into the record's detail. The detail is built the first time it opens.
local ROW = {}

function ROW:Init()
    self:SetMouseInputEnabled(true)
    self:SetCursor("hand")

    self.headTall = ScreenScale(12)
    self:SetTall(self.headTall)

    self.openFrac = 0
    self.bOpen = false
    self.bFocused = false
    self.freshTime = -FRESH_TIME
    self.pressTime = -1
end

--- Binds the record this row shows, and the page it answers to.
---@realm client
---@param entry table
---@param section Panel The Logs section.
function ROW:SetEntry(entry, section)
    self.entry = entry
    self.section = section
    self.def = logs:GetType(entry.type)
    self.clock = logs:FormatClock(entry.time)
    self.spacedType = kit.Spaced(marauth.language:Translate(self.def.label))
end

--- Washes the row and slides it in, for a record that has just arrived.
---@realm client
function ROW:MarkFresh()
    self.freshTime = RealTime()
end

--- Marks the row as the one the keyboard is on.
---@realm client
---@param bFocused boolean
function ROW:SetFocused(bFocused)
    self.bFocused = bFocused == true
end

--- Whether the row is open.
---@realm client
---@return boolean bOpen
function ROW:IsOpen()
    return self.bOpen
end

--- Opens or closes the row, building its detail the first time.
---@realm client
---@param bOpen boolean
function ROW:SetOpen(bOpen)
    bOpen = bOpen == true
    if ( bOpen == self.bOpen ) then return end

    if ( bOpen and !IsValid(self.detail) ) then
        self:BuildDetail()
    end

    self.bOpen = bOpen
    kit.PlaySound(bOpen and MARAUTH_SOUNDS_UI_ENTER or MARAUTH_SOUNDS_UI_BACK, 0.6)
end

--- Opens a closed row or closes an open one.
---@realm client
function ROW:Toggle()
    self:SetOpen(!self.bOpen)
end

function ROW:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    local _, y = self:CursorPos()
    if ( y > self.headTall ) then return end

    self.pressTime = RealTime()

    if ( IsValid(self.section) ) then
        self.section:FocusRow(self)
    end

    self:Toggle()
end

function ROW:OnCursorEntered()
    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER, 0.4)
end

--- Adds one fact to a list when it has a value.
---@realm client
---@param facts table
---@param caption string
---@param value any
---@param color? Color
local function addFact(facts, caption, value, color)
    if ( value == nil or value == "" ) then return end

    facts[#facts + 1] = { caption = caption, value = tostring(value), color = color }
end

--- The facts a record's detail lists, in the platform's order, leaving out any it does not have.
---@realm client
---@return table facts Array of `{ caption, value, color? }`.
function ROW:GetFacts()
    local entry = self.entry
    local data = istable(entry.data) and entry.data or {}
    local facts = {}

    local actor = data.charName or ( entry.actorName != "" and entry.actorName ) or ( entry.actorID == "" and marauth.language:Get("admin.panel.logs.fact.console") ) or nil
    local category = logs.categoryByID[entry.category]

    addFact(facts, marauth.language:Get("admin.panel.logs.fact.actor"), actor)

    if ( data.charName and entry.actorName != "" and entry.actorName != data.charName ) then
        addFact(facts, marauth.language:Get("admin.panel.logs.fact.account"), entry.actorName)
    end

    addFact(facts, marauth.language:Get("admin.panel.logs.fact.actorid"), entry.actorID)
    addFact(facts, marauth.language:Get("admin.panel.logs.fact.target"), entry.targetName != "" and entry.targetName or nil)
    addFact(facts, marauth.language:Get("admin.panel.logs.fact.targetid"), entry.targetID)

    if ( isstring(data.reason) and data.reason != "" ) then
        addFact(facts, marauth.language:Get("admin.panel.logs.fact.reason"), data.reason)
    end

    if ( data.from != nil and !istable(data.from) ) then
        addFact(facts, marauth.language:Get("admin.panel.logs.fact.before"), data.from)
    end

    if ( data.to != nil and !istable(data.to) ) then
        addFact(facts, marauth.language:Get("admin.panel.logs.fact.after"), data.to)
    end

    addFact(facts, marauth.language:Get("admin.panel.logs.fact.category"), category and marauth.language:Translate(category.name) or entry.category)
    addFact(facts, marauth.language:Get("admin.panel.logs.fact.event"), marauth.language:Get("admin.panel.pair", marauth.language:Translate(self.def.label), entry.type))
    addFact(facts, marauth.language:Get("admin.panel.logs.fact.recorded"), marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M:%S", entry.time), kit.RelativeTime(entry.time)))
    addFact(facts, marauth.language:Get("admin.panel.logs.fact.record"), entry.id > 0 and marauth.language:Get("admin.panel.logs.record.number", entry.id) or marauth.language:Get("admin.panel.logs.fact.live"), entry.id <= 0 and MARAUTH_COLOR_WARNING or nil)

    return facts
end

--- A short name for a person on a record, for the actions that follow them up.
---@realm client
---@param id string
---@param name string|nil
---@return string label
local function personLabel(id, name)
    if ( isstring(name) and name != "" ) then return name end

    return id
end

--- Adds the actions that follow a record up: copying its ids, opening everything recorded about either person, going to whoever acted, and their Steam profile.
---@realm client
---@param actions Panel An actions row.
function ROW:BuildActions(actions)
    local entry = self.entry
    local data = istable(entry.data) and entry.data or {}
    local section = self.section
    local actorLabel = personLabel(entry.actorID, data.charName or entry.actorName)
    local targetLabel = personLabel(entry.targetID, entry.targetName)

    if ( entry.id > 0 ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.action.copy.event"), function()
            logs:Copy(entry.id, marauth.language:Get("admin.panel.logs.copy.event"))
        end, { tip = marauth.language:Get("admin.panel.logs.action.copy.event"), tipBody = marauth.language:Get("admin.panel.logs.action.copy.event.body") })
    end

    if ( entry.actorID != "" ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.action.copy.actor"), function()
            logs:Copy(entry.actorID, marauth.language:Get("admin.panel.logs.players.copy.label", actorLabel))
        end, { tip = marauth.language:Get("admin.panel.logs.action.copy.actor"), tipBody = marauth.language:Get("admin.panel.logs.action.copy.actor.body") })
    end

    if ( entry.targetID != "" ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.action.copy.target"), function()
            logs:Copy(entry.targetID, marauth.language:Get("admin.panel.logs.players.copy.label", targetLabel))
        end, { tip = marauth.language:Get("admin.panel.logs.action.copy.target"), tipBody = marauth.language:Get("admin.panel.logs.action.copy.target.body") })
    end

    if ( entry.actorID != "" and IsValid(section) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.action.all", actorLabel), function()
            section:ShowPerson(entry.actorID, actorLabel)
        end, { accent = MARAUTH_COLOR_INFO, tip = marauth.language:Get("admin.panel.logs.action.all.tip"), tipBody = marauth.language:Get("admin.panel.logs.action.all.body") })
    end

    if ( entry.targetID != "" and entry.targetID != entry.actorID and IsValid(section) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.action.all", targetLabel), function()
            section:ShowPerson(entry.targetID, targetLabel)
        end, { accent = MARAUTH_COLOR_INFO, tip = marauth.language:Get("admin.panel.logs.action.all.tip"), tipBody = marauth.language:Get("admin.panel.logs.action.all.body") })
    end

    local online = entry.actorID != "" and player.GetBySteamID64(entry.actorID) or nil

    if ( IsValid(online) and online != LocalPlayer() and marauth.command.registry and marauth.command.registry["goto"] ) then
        kit.Action(actions, marauth.language:Get("admin.panel.logs.players.goto"), function()
            marauth.command:Send("/goto " .. entry.actorID)
        end, { tip = marauth.language:Get("admin.panel.logs.players.goto"), tipBody = marauth.language:Get("admin.panel.logs.action.goto.body") })
    end

    if ( entry.actorID != "" ) then
        kit.Action(actions, marauth.language:Get("admin.panel.access.action.profile"), function()
            gui.OpenURL("https://steamcommunity.com/profiles/" .. entry.actorID)
        end, { tip = marauth.language:Get("admin.panel.access.action.profile"), tipBody = marauth.language:Get("admin.panel.logs.action.profile.body") })
    end
end

--- Builds the open row: the sentence in full, the facts, the follow-up actions, and the record's data behind a toggle.
---@realm client
function ROW:BuildDetail()
    local entry = self.entry

    self.detail = self:Add("EditablePanel")
    self.detail:SetPos(ScreenScale(11), self.headTall)
    self.detail:SetMouseInputEnabled(true)
    kit.KeepDockOrder(self.detail)

    kit.Body(self.detail, marauth.language:Translate(entry.summary), MARAUTH_COLOR_WHITE_80)

    local facts = self.detail:Add("DIconLayout")
    facts:Dock(TOP)
    facts:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))
    facts:SetSpaceX(ScreenScale(4))
    facts:SetSpaceY(ScreenScale(1))
    facts.Think = kit.ApplyReveal
    kit.Stamp(self.detail, facts)

    local list = self:GetFacts()
    self.factPanels = {}

    for i = 1, #list do
        local fact = facts:Add("marauth.admin.logs.fact")
        fact:SetInfo(list[i].caption, list[i].value, list[i].color)
        self.factPanels[i] = fact
    end

    self:BuildActions(kit.Actions(self.detail))

    local holder = self.detail:Add("Panel")
    holder:Dock(TOP)
    holder:SetTall(ScreenScale(9))
    holder.Think = kit.ApplyReveal
    kit.Stamp(self.detail, holder)

    local toggle = holder:Add("marauth.kit.inline")
    toggle:Dock(LEFT)
    toggle:SetAction(marauth.language:Get("admin.panel.logs.data.toggle", entry.id > 0 and marauth.language:Get("admin.panel.logs.record.number", entry.id) or entry.type))

    toggle:SetCallback(function()
        self:ToggleRaw()
    end)

    kit.Tip(toggle, marauth.language:Get("admin.panel.logs.data.title"), marauth.language:Get("admin.panel.logs.data.body"))

    self.detail:InvalidateLayout(true)
end

--- Shows or hides the record's data as stored.
---@realm client
function ROW:ToggleRaw()
    if ( IsValid(self.raw) ) then
        self.raw:SetVisible(!self.raw:IsVisible())
        self.detail:InvalidateLayout()
        return
    end

    local json = util.TableToJSON(istable(self.entry.data) and self.entry.data or {}, true) or "{}"

    self.raw = kit.Body(self.detail, string.gsub(json, "\t", "    "), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
    self.raw:DockMargin(0, ScreenScale(1), 0, ScreenScale(2))
    self.detail:InvalidateLayout()
end

--- The height the open detail needs at its current width.
---@realm client
---@return number tall
function ROW:GetDetailTall()
    if ( !IsValid(self.detail) ) then return 0 end

    self.detail:SizeToChildren(false, true)

    return self.detail:GetTall() + ScreenScale(4)
end

function ROW:PerformLayout(width)
    if ( !IsValid(self.detail) ) then return end

    local detailWide = width - ScreenScale(11) - ScreenScale(3)
    if ( self.detail:GetWide() == detailWide ) then return end

    self.detail:SetWide(detailWide)

    local factWide = math.max(ScreenScale(70), math.floor(( detailWide - ScreenScale(8) ) / 3))
    for i = 1, #( self.factPanels or {} ) do
        self.factPanels[i]:SetWide(factWide)
    end

    self.detail:InvalidateLayout(true)
end

function ROW:Think()
    kit.ApplyReveal(self)

    local target = self.bOpen and 1 or 0
    if ( self.openFrac == target and !self.bOpen ) then return end

    self.openFrac = kit.Damp(self.openFrac, target, MARAUTH_KIT_DAMP_SMOOTH + 2)

    local tall = self.headTall + math.floor(self:GetDetailTall() * kit.Ease(self.openFrac))
    if ( tall == self:GetTall() ) then return end

    self:SetTall(tall)

    if ( IsValid(self.detail) ) then
        self.detail:SetVisible(self.openFrac > 0.01)
        self.detail:SetAlpha(255 * kit.Ease(self.openFrac))
    end

    local feed = self:GetParent()
    if ( IsValid(feed) ) then
        feed:InvalidateLayout()
    end
end

--- Turns one point of the chevron about its centre and scales it to screen space.
---@realm client
---@param x number Centre.
---@param y number Centre.
---@param size number Scale.
---@param cosine number
---@param sine number
---@param px number
---@param py number
---@return number x
---@return number y
local function turnPoint(x, y, size, cosine, sine, px, py)
    return x + ( px * cosine - py * sine ) * size, y + ( px * sine + py * cosine ) * size
end

--- Paints the chevron, turned toward open as the row opens.
---@realm client
---@param x number Centre.
---@param y number Centre.
---@param color Color
function ROW:PaintChevron(x, y, color)
    local size = ScreenScale(1.6)
    local angle = math.rad(90 * kit.Ease(self.openFrac))
    local cosine, sine = math.cos(angle), math.sin(angle)

    local ax, ay = turnPoint(x, y, size, cosine, sine, -0.5, -1)
    local bx, by = turnPoint(x, y, size, cosine, sine, 0.5, 0)
    local cx, cy = turnPoint(x, y, size, cosine, sine, -0.5, 1)

    surface.SetDrawColor(color)
    surface.DrawLine(ax, ay, bx, by)
    surface.DrawLine(bx, by, cx, cy)
end

--- The event type and the sentence cut to fit the row, measured once per width rather than every frame, since a feed holds hundreds of rows.
---@realm client
---@param width number
---@param x number Where the event type column starts.
---@return table fit `{ type?, typeWide, summary }`.
function ROW:GetFittedText(width, x)
    if ( self.fit and self.fit.width == width ) then return self.fit end

    local fit = { width = width, typeWide = 0 }

    if ( width >= ScreenScale(NARROW_UNITS) ) then
        fit.typeWide = ScreenScale(64)
        fit.type = kit.Ellipsize(self.spacedType, "marauth.kit.meta", fit.typeWide - ScreenScale(3))
    end

    fit.summary = kit.Ellipsize(marauth.language:Translate(self.entry.summary), "marauth.kit.body", width - x - fit.typeWide - ScreenScale(3))
    self.fit = fit

    return fit
end

function ROW:Paint(width, height)
    if ( !self.entry ) then return end

    local headTall = self.headTall
    local now = RealTime()
    local bHovered = self:IsHovered() and select(2, self:CursorPos()) <= headTall
    local hover = kit.Hover(self, bHovered or self.bFocused)
    local open = kit.Ease(self.openFrac)
    local fresh = 1 - math.Clamp(( now - self.freshTime ) / FRESH_TIME, 0, 1)
    local enter = kit.Ease(( now - self.freshTime ) / ENTER_TIME)
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2) - ( 1 - enter ) * ScreenScale(2)

    if ( open > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 6 * open))
    end

    kit.Wash(width, headTall, hover, 10)

    if ( fresh > 0.001 ) then
        marauth.render.Draw(0, 0, 0, width, headTall, ColorAlpha(MARAUTH_COLOR_SUCCESS, 34 * fresh))
    end

    local accent = math.max(open, self.bFocused and 1 or 0, hover * 0.6)
    if ( accent > 0.01 ) then
        marauth.render.Draw(0, 0, 0, 1, height, ColorAlpha(MARAUTH_COLOR_WHITE, 220 * accent))
    end

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_05)

    local centerY = headTall / 2 + slide
    local x = ScreenScale(4)

    self:PaintChevron(x, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(math.max(hover, open), 90, 230)))

    x = x + ScreenScale(5)
    draw.SimpleText(self.clock, "marauth.kit.small", x, centerY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    x = x + kit.TextSize("00:00:00", "marauth.kit.small") + ScreenScale(5)

    local fit = self:GetFittedText(width, x)

    if ( fit.type ) then
        draw.SimpleText(fit.type, "marauth.kit.meta", x, centerY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        x = x + fit.typeWide
    end

    draw.SimpleText(fit.summary, "marauth.kit.body", x, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(math.max(hover, open), 200, 255)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local press = ( now - self.pressTime ) / 0.3
    if ( press < 1 ) then
        marauth.render.Draw(0, 0, 0, width, headTall, ColorAlpha(MARAUTH_COLOR_WHITE, 16 * ( 1 - kit.Ease(press) )))
    end
end

vgui.Register("marauth.admin.logs.row", ROW, "Panel")

---@class marauth.admin.logs.feed : Panel
--- The record list. Holds records newest first, lays out a day heading wherever the date changes, and sizes itself to its rows so the page around it scrolls. Records are added with `SetEntries`, `Insert` and `Append`; it never reorders a row someone has open.
local FEED = {}

function FEED:Init()
    self:SetMouseInputEnabled(true)

    self.entries = {}
    self.rows = {}
    self.days = {}
    self.state = "loading"
    self.emptyTall = ScreenScale(46)
    self:SetTall(self.emptyTall)
end

--- Binds the Logs section rows answer to.
---@realm client
---@param section Panel
function FEED:SetSection(section)
    self.section = section
end

--- Sorts records newest first, by time then by id.
---@realm client
---@param a table
---@param b table
---@return boolean
local function newestFirst(a, b)
    if ( a.time != b.time ) then return a.time > b.time end

    return a.id > b.id
end

--- The row showing a record, made the first time it is needed.
---@realm client
---@param entry table
---@return Panel row
function FEED:GetRow(entry)
    local row = self.rows[entry.id]
    if ( IsValid(row) ) then return row end

    row = self:Add("marauth.admin.logs.row")
    row:SetEntry(entry, self.section)
    row:SetWide(self:GetWide())
    self.rows[entry.id] = row

    return row
end

--- Replaces every record, for a new filter. The first rows join the reveal cascade when asked to.
---@realm client
---@param entries table Newest first.
---@param bAnimate? boolean
function FEED:SetEntries(entries, bAnimate)
    for _, row in pairs(self.rows) do
        if ( IsValid(row) ) then row:Remove() end
    end

    for _, day in pairs(self.days) do
        if ( IsValid(day) ) then day:Remove() end
    end

    self.rows = {}
    self.days = {}
    self.entries = {}
    self.kitRevealCount = 0

    local seen = {}

    for i = 1, #entries do
        local entry = entries[i]

        if ( !seen[entry.id] ) then
            seen[entry.id] = true
            self.entries[#self.entries + 1] = entry
        end
    end

    table.sort(self.entries, newestFirst)

    for i = 1, #self.entries do
        local row = self:GetRow(self.entries[i])

        if ( bAnimate and i <= ENTERING_ROWS ) then
            kit.Stamp(self, row)
        end
    end

    self:Arrange()
end

--- Adds records that arrived live, washed and sliding in at the top.
---@realm client
---@param entries table
function FEED:Insert(entries)
    for i = 1, #entries do
        local entry = entries[i]

        if ( !self.rows[entry.id] ) then
            self.entries[#self.entries + 1] = entry
            self:GetRow(entry):MarkFresh()
        end
    end

    table.sort(self.entries, newestFirst)
    self:Arrange()
end

--- Adds an older page at the bottom.
---@realm client
---@param entries table
function FEED:Append(entries)
    for i = 1, #entries do
        local entry = entries[i]

        if ( !self.rows[entry.id] ) then
            self.entries[#self.entries + 1] = entry
            self:GetRow(entry)
        end
    end

    table.sort(self.entries, newestFirst)
    self:Arrange()
end

--- Drops the oldest records past a count, so a feed left open all evening stays light. Open rows are kept.
---@realm client
---@param limit number
---@return boolean bTrimmed
function FEED:Trim(limit)
    if ( #self.entries <= limit ) then return false end

    local kept = {}

    for i = 1, #self.entries do
        local entry = self.entries[i]
        local row = self.rows[entry.id]

        if ( i <= limit or ( IsValid(row) and row:IsOpen() ) ) then
            kept[#kept + 1] = entry
        elseif ( IsValid(row) ) then
            row:Remove()
            self.rows[entry.id] = nil
        end
    end

    self.entries = kept
    self:Arrange()

    return true
end

--- The records shown, newest first.
---@realm client
---@return table entries
function FEED:GetEntries()
    return self.entries
end

--- The oldest record shown, which is where the next older page starts.
---@realm client
---@return table|nil entry
function FEED:GetOldest()
    return self.entries[#self.entries]
end

--- The rows in display order, for keyboard movement.
---@realm client
---@return table rows
function FEED:GetRowsInOrder()
    local ordered = {}

    for i = 1, #self.entries do
        local row = self.rows[self.entries[i].id]
        if ( IsValid(row) ) then
            ordered[#ordered + 1] = row
        end
    end

    return ordered
end

--- Sets what the feed says when it has no records: still loading, failed, or nothing matching.
---@realm client
---@param state string `"loading"`, `"failed"` or `"empty"`.
function FEED:SetState(state)
    self.state = state
end

--- The heading for one day, made the first time it is needed.
---@realm client
---@param key string
---@param time number
---@return Panel day
function FEED:GetDay(key, time)
    local day = self.days[key]
    if ( IsValid(day) ) then return day end

    day = self:Add("marauth.admin.logs.day")
    day:SetDay(time)
    day:SetWide(self:GetWide())
    self.days[key] = day

    return day
end

--- Places every heading and row top to bottom and sizes the feed to them, removing headings for days no longer shown.
---@realm client
function FEED:Arrange()
    local width = self:GetWide()
    local y = 0
    local seen = {}
    local lastKey = nil

    for i = 1, #self.entries do
        local entry = self.entries[i]
        local key = logs:DayKey(entry.time)

        if ( key != lastKey ) then
            local day = self:GetDay(key, entry.time)
            day:SetPos(0, y)
            day:SetWide(width)
            y = y + day:GetTall()
            seen[key] = true
            lastKey = key
        end

        local row = self:GetRow(entry)
        row:SetPos(0, y)

        if ( row:GetWide() != width ) then
            row:SetWide(width)
        end

        y = y + row:GetTall()
    end

    for key, day in pairs(self.days) do
        if ( !seen[key] ) then
            if ( IsValid(day) ) then day:Remove() end
            self.days[key] = nil
        end
    end

    local tall = #self.entries > 0 and y or self.emptyTall
    if ( tall != self:GetTall() ) then
        self:SetTall(tall)
        self:InvalidateParent()
    end
end

function FEED:PerformLayout()
    self:Arrange()
end

--- What the feed says when it has no records.
---@realm client
---@return string title
---@return string body
function FEED:GetEmptyText()
    if ( self.state == "loading" ) then
        return marauth.language:Get("admin.panel.logs.state.loading"), marauth.language:Get("admin.panel.logs.feed.loading.body")
    end

    if ( self.state == "failed" ) then
        return marauth.language:Get("admin.panel.logs.state.failed"), marauth.language:Get("admin.panel.logs.feed.failed.body")
    end

    return marauth.language:Get("admin.panel.logs.feed.empty.title"), marauth.language:Get("admin.panel.logs.feed.empty.body")
end

function FEED:Paint(width, height)
    if ( #self.entries > 0 ) then return end

    local title, body = self:GetEmptyText()
    local pulse = self.state == "loading" and ( 0.55 + 0.45 * math.abs(math.sin(RealTime() * 2.4)) ) or 1
    local y = height / 2 - ScreenScale(5)

    kit.Rule(width * 0.3, y - ScreenScale(5), width * 0.4, MARAUTH_COLOR_WHITE_10)
    draw.SimpleText(kit.Spaced(title), "marauth.kit.section", width / 2, y, ColorAlpha(MARAUTH_COLOR_WHITE, 110 * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(kit.Ellipsize(body, "marauth.kit.small", width - ScreenScale(8)), "marauth.kit.small", width / 2, y + ScreenScale(9), MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.logs.feed", FEED, "Panel")

---@class marauth.admin.logs.bar : Panel
--- The bar over the feed: whether it is live, how many records it holds, the keys that drive it, a button for records that arrived while it was held, and pause. It sticks to the top of the page once the feed scrolls under it, gaining a soft scrim behind it.
local BAR = {}

function BAR:Init()
    self:SetTall(ScreenScale(15))

    self.stuckFrac = 0
    self.bStuck = false
    self.accent = MARAUTH_COLOR_WHITE
    self.shownR, self.shownG, self.shownB = 255, 255, 255
    self.spacedStatus = ""
    self.bPulse = false

    self.toggle = kit.Action(self, marauth.language:Get("admin.panel.logs.bar.pause"), function()
        if ( IsValid(self.section) ) then
            self.section:TogglePause()
        end
    end, { tip = marauth.language:Get("admin.panel.logs.bar.pause"), tipBody = marauth.language:Get("admin.panel.logs.bar.pause.body") })

    self.pending = kit.Action(self, marauth.language:Get("admin.panel.logs.bar.pending"), function()
        if ( IsValid(self.section) ) then
            self.section:ShowPending()
        end
    end, { bPrimary = true, tip = marauth.language:Get("admin.panel.logs.bar.pending"), tipBody = marauth.language:Get("admin.panel.logs.bar.pending.body") })

    self.pending:SetVisible(false)

    self.hint = marauth.language:Get("admin.panel.logs.bar.keys")
end

--- Binds the state the bar shows.
---@realm client
---@param status string State word.
---@param accent Color
---@param bPulse boolean Whether the pip rings, for a live feed.
---@param count number Records shown.
---@param pending number Records held back.
---@param bHeld boolean Whether the toggle should offer to resume.
function BAR:SetState(status, accent, bPulse, count, pending, bHeld)
    local text = marauth.language:GetPlural("admin.panel.logs.bar.entries", count, status, logs:FormatCount(count))
    if ( text != self.statusText ) then
        self.statusText = text
        self.spacedStatus = kit.Spaced(text)
    end

    self.accent = accent
    self.bPulse = bPulse

    local toggleText = marauth.language:Get(bHeld and "admin.panel.logs.bar.resume" or "admin.panel.logs.bar.pause")
    if ( toggleText != self.toggleText ) then
        self.toggleText = toggleText
        self.toggle:SetWide(0)
        self.toggle:SetAction(toggleText, bHeld and MARAUTH_COLOR_SUCCESS or nil)
        self:InvalidateLayout()
    end

    local pendingText = pending > 0 and marauth.language:GetPlural("admin.panel.logs.bar.new", pending, logs:FormatCount(pending)) or nil
    if ( pendingText != self.pendingText ) then
        self.pendingText = pendingText
        self.pending:SetVisible(pendingText != nil)

        if ( pendingText ) then
            self.pending:SetWide(0)
            self.pending:SetAction(pendingText)
            self.pendingPop = RealTime()
        end

        self:InvalidateLayout()
    end
end

--- Sets whether the bar is stuck to the top of the page.
---@realm client
---@param bStuck boolean
function BAR:SetStuck(bStuck)
    self.bStuck = bStuck == true
end

function BAR:PerformLayout(width, height)
    local buttonTall = ScreenScale(10)
    local y = math.floor(( height - buttonTall ) / 2)
    local x = width

    self.toggle:SetTall(buttonTall)
    x = x - self.toggle:GetWide()
    self.toggle:SetPos(x, y)

    if ( self.pending:IsVisible() ) then
        self.pending:SetTall(buttonTall)
        x = x - ScreenScale(2) - self.pending:GetWide()
        self.pending:SetPos(x, y)
    end

    self.actionsLeft = x
end

function BAR:OnMouseWheeled(delta)
    if ( !IsValid(self.section) ) then return false end

    return self.section.page:OnMouseWheeled(delta)
end

function BAR:Think()
    self.stuckFrac = kit.Damp(self.stuckFrac, self.bStuck and 1 or 0)
    self.shownR = kit.Damp(self.shownR, self.accent.r, MARAUTH_KIT_DAMP_SMOOTH)
    self.shownG = kit.Damp(self.shownG, self.accent.g, MARAUTH_KIT_DAMP_SMOOTH)
    self.shownB = kit.Damp(self.shownB, self.accent.b, MARAUTH_KIT_DAMP_SMOOTH)
end

function BAR:Paint(width, height)
    if ( self.stuckFrac > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_BLACK, 242 * self.stuckFrac))

        marauth.render().Rect(0, height, width, ScreenScale(5)):Material(MARAUTH_MATERIAL_GRADIENT_DOWN):Color(0, 0, 0, 160 * self.stuckFrac):Draw()
    end

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    local color = Color(self.shownR, self.shownG, self.shownB)
    local pip = ScreenScale(2.2)
    local pipX = pip / 2 + ScreenScale(0.5)
    local centerY = height / 2

    marauth.render.DrawCircle(pipX, centerY, pip, color)

    if ( self.bPulse ) then
        local ring = ( RealTime() % 2.2 ) / 2.2
        marauth.render.DrawCircleOutlined(pipX, centerY, pip + ScreenScale(4) * kit.Ease(ring), ColorAlpha(color, 140 * ( 1 - ring )), 1)
    end

    local textX = pip + ScreenScale(4)
    local statusWide = kit.TextSize(self.spacedStatus, "marauth.kit.meta")

    draw.SimpleText(self.spacedStatus, "marauth.kit.meta", textX, centerY, ColorAlpha(color, 230), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local hintRight = ( self.actionsLeft or width ) - ScreenScale(4)
    local hintWide = kit.TextSize(self.hint, "marauth.kit.small")

    if ( hintRight - hintWide > textX + statusWide + ScreenScale(6) ) then
        draw.SimpleText(self.hint, "marauth.kit.small", hintRight, centerY, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

vgui.Register("marauth.admin.logs.bar", BAR, "Panel")
