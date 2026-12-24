--- The Logs section of the admin panel, laid out like the platform's Logs workspace: a state header, the stat band and activity bars, views for the feed and for live players, the filter toolbar, and the feed itself, live. The feed holds new records back while it is paused, while older pages are being read and while the staff member has scrolled into it, and shows them on request, so a row never moves under someone reading it. The section is registered in `shared/sections/logs.lua`; this file supplies the panel it names.
---@realm client

local logs = marauth.admin.logs
local kit = marauth.kit

--- Records the feed keeps before it lets the oldest go.
local FEED_LIMIT = 600

--- Seconds between refreshes of the overview's totals, which also moves the bars on.
local STATS_INTERVAL = 120

--- Seconds a history request may take before the feed stops waiting for it.
local REQUEST_TIMEOUT = 10

--- How far into the feed, in `ScreenScale` units, the page has to scroll before new records are held back.
local READING_UNITS = 20

--- Keys that drive the feed while the page has the keyboard, mapped to the method each runs.
local KEYS = {
    [KEY_J] = "FocusNext",
    [KEY_K] = "FocusPrevious",
    [KEY_ENTER] = "ToggleFocused",
    [KEY_SLASH] = "FocusSearch",
    [KEY_P] = "TogglePause",
}

---@class marauth.admin.section.logs : EditablePanel
local PANEL = {}

function PANEL:Init()
    local memory = logs.memory

    self.filter = logs:NormalizeFilter(memory.filter)
    self.personName = memory.personName
    self.view = memory.view == "players" and "players" or "feed"
    self.pending = {}
    self.known = {}
    self.early = {}
    self.keyDown = {}
    self.bPaused = false
    self.bBrowsing = false
    self.bLoading = false
    self.bLoadingMore = false
    self.nextStats = 0

    self.page = self:Add("marauth.kit.page")
    self.page:SetColumn(false)

    self.status = self.page:Add("marauth.admin.status")
    self.status:Dock(TOP)
    self.status:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    kit.Stamp(self.page, self.status)
    kit.Tip(self.status, marauth.language:Get("admin.panel.logs.title"), marauth.language:Get("admin.panel.logs.retention", MARAUTH_CONFIG_LOGS_RETENTION_DAYS))

    self.overview = self.page:Add("marauth.admin.logs.overview")
    self.overview:Dock(TOP)
    self.overview:DockMargin(0, 0, 0, ScreenScale(5))

    self.overview.OnPickBar = function(_, from, to)
        self:SetRange(from, to)
    end

    kit.Stamp(self.page, self.overview)

    self:BuildViews()

    self.toolbar = self.page:Add("marauth.admin.logs.toolbar")
    self.toolbar:Dock(TOP)

    self.toolbar.OnFilterChanged = function(_, filter)
        self:ApplyFilter(filter)
    end

    kit.Stamp(self.page, self.toolbar)

    self.anchor = self.page:Add("Panel")
    self.anchor:Dock(TOP)
    self.anchor:SetTall(ScreenScale(15))
    self.anchor:DockMargin(0, ScreenScale(2), 0, ScreenScale(1))
    self.anchor:SetMouseInputEnabled(false)

    self.feed = self.page:Add("marauth.admin.logs.feed")
    self.feed:Dock(TOP)
    self.feed:SetSection(self)
    kit.Stamp(self.page, self.feed)

    self.more = self.page:Add("Panel")
    self.more:Dock(TOP)
    self.more:DockMargin(0, ScreenScale(4), 0, 0)
    self.more:SetTall(ScreenScale(12))

    self.moreButton = kit.Action(self.more, marauth.language:Get("admin.panel.logs.older"), function()
        self:LoadOlder()
    end, { tip = marauth.language:Get("admin.panel.logs.older"), tipBody = marauth.language:Get("admin.panel.logs.older.body") })

    self.moreButton:Dock(FILL)

    self.players = self.page:Add("marauth.admin.logs.players")
    self.players:Dock(TOP)
    self.players:SetSection(self)

    self.bar = self:Add("marauth.admin.logs.bar")
    self.bar:SetZPos(10)
    self.bar.section = self

    self:ListenFor("OnLogsPage", self.OnPage)
    self:ListenFor("OnLogsStats", self.OnStats)
    self:ListenFor("OnLogsLive", self.OnLive)

    self.toolbar:SetFilter(self.filter, self.personName)
    self.overview:SetRange(self.filter.from, self.filter.to)
    self:SetView(self.view, true)
    self:Reload()
    self:RequestStats()
end

--- Builds the two views over the page: the feed with the last day's total, and live players with how many are on.
---@realm client
function PANEL:BuildViews()
    local row = self.page:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, ScreenScale(5))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))
    row:SetTall(ScreenScale(10))
    row.Think = kit.ApplyReveal
    kit.Stamp(self.page, row)

    self.viewChips = {}

    local views = {
        { id = "feed", tip = marauth.language:Get("admin.panel.logs.view.feed.tip"), body = marauth.language:Get("admin.panel.logs.view.feed.body") },
        { id = "players", tip = marauth.language:Get("admin.panel.logs.view.players.tip"), body = marauth.language:Get("admin.panel.logs.view.players.body") },
    }

    for i = 1, #views do
        local view = views[i]

        local chip = row:Add("marauth.kit.choice")
        chip.Think = function(this)
            this:SetSelected(self.view == view.id)
        end

        chip.DoClick = function()
            self:SetView(view.id)
        end

        kit.Tip(chip, view.tip, view.body)

        self.viewChips[view.id] = chip
    end

    self.viewRow = row
    self:RefreshViewLabels()
end

--- Rewrites the views' labels with their counts.
---@realm client
function PANEL:RefreshViewLabels()
    local stats = self.stats
    local total = istable(stats) and logs:FormatCount(stats.total or 0) or "..."
    local online = logs:FormatCount(#player.GetHumans())
    local feedLabel = marauth.language:Get("admin.panel.logs.view.feed", total)
    local playersLabel = marauth.language:Get("admin.panel.logs.view.players", online)

    if ( feedLabel != self.feedLabel ) then
        self.feedLabel = feedLabel
        self.viewChips.feed:SetWide(0)
        self.viewChips.feed:SetChoice(feedLabel)
        self.viewRow:InvalidateLayout()
    end

    if ( playersLabel != self.playersLabel ) then
        self.playersLabel = playersLabel
        self.viewChips.players:SetWide(0)
        self.viewChips.players:SetChoice(playersLabel)
        self.viewRow:InvalidateLayout()
    end
end

--- Switches between the feed and live players. The feed keeps running underneath either way.
---@realm client
---@param view string `"feed"` or `"players"`.
---@param bInstant? boolean
function PANEL:SetView(view, bInstant)
    self.view = view
    logs.memory.view = view

    local bFeed = view == "feed"
    self.toolbar:SetVisible(bFeed)
    self.anchor:SetVisible(bFeed)
    self.feed:SetVisible(bFeed)
    self.more:SetVisible(bFeed and self.bMore == true)
    self.players:SetVisible(!bFeed)
    self.bar:SetVisible(bFeed)

    if ( !bFeed ) then
        self.players:Refresh(true)
    end

    self.page:GetCanvas():InvalidateLayout()

    if ( !bInstant ) then
        kit.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
    end
end

--- Listens for a hook for as long as the panel lives.
---@realm client
---@param event string
---@param method function Called as `method(self, ...)`.
function PANEL:ListenFor(event, method)
    local id = "marauth.admin.section.logs." .. tostring(self)

    self.hooks = self.hooks or {}
    self.hooks[event] = id

    hook.Add(event, id, function(...)
        if ( !IsValid(self) ) then
            hook.Remove(event, id)
            return
        end

        method(self, ...)
    end)
end

function PANEL:OnRemove()
    for event, id in pairs(self.hooks or {}) do
        hook.Remove(event, id)
    end

    logs:Unsubscribe(self.subscriptionToken or 0)
end

--- Remembers the filter for the session, so the page reopens on it.
---@realm client
function PANEL:Remember()
    logs.memory.filter = table.Copy(self.filter)
    logs.memory.personName = self.filter.person and self.personName or nil
end

--- Applies a new filter: the feed starts over on it, and the totals follow when the person changed.
---@realm client
---@param filter table A normalized filter.
function PANEL:ApplyFilter(filter)
    local bPersonChanged = filter.person != self.filter.person

    if ( !filter.person ) then
        self.personName = nil
    end

    self.filter = filter
    self:Remember()
    self.toolbar:SetFilter(filter, self.personName)
    self.overview:SetRange(filter.from, filter.to)
    self:Reload()

    if ( bPersonChanged ) then
        self:RequestStats()
    end
end

--- Narrows the feed to one bar's half hour.
---@realm client
---@param from number
---@param to number
function PANEL:SetRange(from, to)
    local filter = table.Copy(self.filter)
    filter.from = from
    filter.to = to
    filter.hours = nil

    self:SetView("feed", true)
    self:ApplyFilter(logs:NormalizeFilter(filter))
end

--- Opens everything recorded about one account, from any row or from live players.
---@realm client
---@param steamID64 string
---@param name? string
function PANEL:ShowPerson(steamID64, name)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    local filter = table.Copy(self.filter)
    filter.person = steamID64
    filter.player = nil

    self.personName = name
    self:SetView("feed", true)
    self:ApplyFilter(logs:NormalizeFilter(filter))
    self.page:GlideTo(0)
end

--- Starts the feed over on the current filter: the first page, and the live feed pointed at it.
---@realm client
function PANEL:Reload()
    self.pending = {}
    self.known = {}
    self.early = {}
    self.bPaused = false
    self.bBrowsing = false
    self.bLoading = true
    self.bLoadingMore = false
    self.bFailed = false
    self.bSkipped = false
    self.bMore = false
    self.focusedRow = nil

    self.feed:SetState("loading")
    self.feed:SetEntries({})
    self.more:SetVisible(false)

    self.pageToken = logs:RequestPage(self.filter)
    self.subscriptionToken = self.pageToken
    self.requestedAt = RealTime()
end

--- Asks for the overview's totals again.
---@realm client
function PANEL:RequestStats()
    self.statsToken = logs:RequestStats(self.filter.person)
    self.nextStats = RealTime() + STATS_INTERVAL
end

--- Takes an answer to a history request: a first page replaces the feed, an older page joins the bottom.
---@realm client
---@param token number
---@param page table
function PANEL:OnPage(token, page)
    if ( token != self.pageToken ) then return end

    local entries = istable(page.entries) and page.entries or {}

    for i = 1, #entries do
        self.known[entries[i].id] = true
    end

    self.bLimited = page.bLimited == true
    self.bMore = page.bMore == true
    self.requestedAt = nil

    if ( page.bAppend ) then
        self.bLoadingMore = false
        self.feed:Append(entries)
    else
        self.bLoading = false
        self.bFailed = page.bFailed == true

        local onPage = {}
        for i = 1, #entries do
            onPage[entries[i].id] = true
        end

        for i = 1, #self.early do
            if ( !onPage[self.early[i].id] ) then
                entries[#entries + 1] = self.early[i]
            end
        end

        self.early = {}
        self.feed:SetEntries(entries, true)
        self.feed:SetState(self.bFailed and "failed" or "empty")
    end

    self.more:SetVisible(self.view == "feed" and self.bMore)
    self.moreButton:SetLocked(false)
    self.moreButton:SetAction(marauth.language:Get("admin.panel.logs.older"))
end

--- Takes new totals for the overview.
---@realm client
---@param token number
---@param stats table
function PANEL:OnStats(token, stats)
    if ( token != self.statsToken ) then return end

    self.stats = stats
    self.overview:SetStats(stats, tonumber(stats.online) or #player.GetHumans())
    self:RefreshViewLabels()
end

--- Whether the feed is holding new records back, and why.
---@realm client
---@return boolean bHeld
---@return string|nil reason `"paused"`, `"browsing"` or `"reading"`.
function PANEL:GetHold()
    if ( self.bPaused ) then return true, "paused" end
    if ( self.bBrowsing ) then return true, "browsing" end
    if ( self:IsReading() ) then return true, "reading" end

    return false, nil
end

--- Whether the staff member has scrolled down into the feed.
---@realm client
---@return boolean bReading
function PANEL:IsReading()
    if ( self.view != "feed" or ( self.jumpUntil and RealTime() < self.jumpUntil ) ) then return false end

    local _, anchorY = self.anchor:GetPos()

    return self.page:GetScrollY() > anchorY + ScreenScale(READING_UNITS)
end

--- Takes records pushed live: they are counted into the totals at once, then shown or held depending on whether the feed is held.
---@realm client
---@param batch table
function PANEL:OnLive(batch)
    local fresh = {}

    for i = 1, #batch.entries do
        local entry = batch.entries[i]

        if ( !self.known[entry.id] ) then
            self.known[entry.id] = true
            fresh[#fresh + 1] = entry
            self.overview:CountLive(entry)
        end
    end

    if ( batch.bSkipped ) then
        self.bSkipped = true
    end

    if ( #fresh == 0 ) then return end

    self:RefreshViewLabels()

    if ( self.bLoading ) then
        for i = 1, #fresh do
            self.early[#self.early + 1] = fresh[i]
        end

        return
    end

    if ( self:GetHold() ) then
        for i = 1, #fresh do
            self.pending[#self.pending + 1] = fresh[i]
        end

        return
    end

    self:ShowEntries(fresh)
end

--- Puts live records into the feed, letting the oldest go past the limit.
---@realm client
---@param entries table
function PANEL:ShowEntries(entries)
    self.feed:Insert(entries)

    if ( self.feed:Trim(FEED_LIMIT) ) then
        self.bMore = true
        self.more:SetVisible(self.view == "feed")
    end
end

--- Shows everything held back, at the top, and goes back to following the feed live. From further down the page it first returns to the top of the feed.
---@realm client
function PANEL:ShowPending()
    if ( self:IsReading() ) then
        local _, anchorY = self.anchor:GetPos()
        self.page:GlideTo(math.max(0, anchorY - ScreenScale(2)))
        self.jumpUntil = RealTime() + 0.8
    end

    self:Resume()
end

--- Lets the feed follow live again and shows what was held back.
---@realm client
function PANEL:Resume()
    self.bPaused = false
    self.bBrowsing = false

    if ( #self.pending == 0 ) then return end

    local pending = self.pending
    self.pending = {}
    self:ShowEntries(pending)
end

--- Pauses the feed, or resumes it when it is held for any reason.
---@realm client
function PANEL:TogglePause()
    if ( self.bPaused or self.bBrowsing ) then
        self:Resume()
    else
        self.bPaused = true
    end

    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Reads the next older page. Browsing holds the feed until it is resumed, as on the platform.
---@realm client
function PANEL:LoadOlder()
    if ( self.bLoading or self.bLoadingMore or !self.bMore ) then return end

    local oldest = self.feed:GetOldest()
    if ( !oldest ) then return end

    self.bLoadingMore = true
    self.bBrowsing = true
    self.moreButton:SetLocked(true)
    self.moreButton:SetAction(marauth.language:Get("admin.panel.logs.state.loading"))
    self.pageToken = logs:RequestPage(self.filter, { time = oldest.time, id = oldest.id })
    self.requestedAt = RealTime()
end

--- Gives up on a history request the server never answered, so the feed does not wait forever.
---@realm client
function PANEL:CheckTimeout()
    if ( !self.requestedAt or RealTime() - self.requestedAt < REQUEST_TIMEOUT ) then return end

    self.requestedAt = nil
    self.pageToken = nil

    if ( self.bLoading ) then
        self.bLoading = false
        self.bFailed = true
        self.feed:SetState("failed")
    end

    if ( self.bLoadingMore ) then
        self.bLoadingMore = false
        self.moreButton:SetLocked(false)
        self.moreButton:SetAction(marauth.language:Get("admin.panel.logs.older"))
    end
end

--- The state the header and the bar show.
---@realm client
---@return string word
---@return Color accent
---@return boolean bPulse
function PANEL:GetStateWord()
    if ( self.bLoading ) then return marauth.language:Get("admin.panel.logs.state.loading"), MARAUTH_COLOR_WHITE, true end
    if ( self.bFailed ) then return marauth.language:Get("admin.panel.logs.state.failed"), MARAUTH_COLOR_ERROR, false end

    local _, reason = self:GetHold()

    if ( reason == "paused" ) then return marauth.language:Get("admin.panel.logs.state.paused"), MARAUTH_COLOR_WARNING, false end
    if ( reason == "browsing" ) then return marauth.language:Get("admin.panel.logs.state.browsing"), MARAUTH_COLOR_WARNING, false end
    if ( reason == "reading" ) then return marauth.language:Get("admin.panel.logs.state.reading"), MARAUTH_COLOR_WARNING, false end

    if ( self.filter.to and self.filter.to < os.time() ) then
        return marauth.language:Get("admin.panel.logs.state.past"), MARAUTH_COLOR_INFO, false
    end

    return marauth.language:Get("admin.panel.logs.state.live"), MARAUTH_COLOR_SUCCESS, true
end

--- Rewrites the header and the bar from the feed's state.
---@realm client
function PANEL:RefreshState()
    local word, accent, bPulse = self:GetStateWord()
    local shown = #self.feed:GetEntries()
    local parts = { marauth.language:Get("admin.panel.logs.state.shown", logs:FormatCount(shown)) }

    if ( istable(self.stats) ) then
        parts[#parts + 1] = marauth.language:Get(self.stats.person and "admin.panel.logs.state.total.person" or "admin.panel.logs.state.total", logs:FormatCount(self.stats.total or 0))
    end

    if ( self.bLimited ) then
        parts[#parts + 1] = marauth.language:Get("admin.panel.logs.state.limited", MARAUTH_CONFIG_LOGS_SEARCH_DAYS)
    end

    if ( self.bSkipped ) then
        parts[#parts + 1] = marauth.language:Get("admin.panel.logs.state.skipped")
    end

    local meta = table.concat(parts, "  ·  ")
    local key = word .. meta

    if ( key != self.stateKey ) then
        self.stateKey = key
        self.status:SetInfo(word, accent, marauth.language:Get("admin.panel.logs.state.body"), meta, ( self.bLimited or self.bSkipped ) and MARAUTH_COLOR_WARNING or nil)
    end

    self.status:SetPulse(bPulse)

    local bHeld = self.bPaused or self.bBrowsing
    self.bar:SetState(word, accent, bPulse, shown, #self.pending, bHeld)
end

--- Keeps the bar over the feed, sliding with the page until it reaches the top and then staying there.
---@realm client
function PANEL:PlaceBar()
    if ( !self.bar:IsVisible() ) then return end

    local _, anchorY = self.anchor:GetPos()
    local offset = anchorY - self.page:GetScrollY()
    local bar = self.page:GetVBar()
    local wide = self.page:GetWide() - ( bar.Enabled and bar:GetWide() + ScreenScale(1) or 0 )

    self.bar:SetPos(0, math.max(0, math.floor(offset)))
    self.bar:SetWide(wide)
    self.bar:SetStuck(offset < 0)
end

--- Whether the page has the keyboard: it is the open section, nothing else such as a dialog has taken the keyboard, and no text field is being typed in.
---@realm client
---@return boolean bActive
function PANEL:HasKeyboard()
    if ( !self:IsVisible() or self.view != "feed" or gui.IsGameUIVisible() ) then return false end
    if ( IsValid(self.shell) and self.shell:GetActivePage() != self ) then return false end

    local focus = vgui.GetKeyboardFocus()
    if ( !IsValid(focus) ) then return true end
    if ( focus:GetClassName() == "TextEntry" ) then return false end

    return focus == self or self:HasParent(focus) or focus:HasParent(self)
end

--- Runs the feed's keys on the frame they go down.
---@realm client
function PANEL:HandleKeys()
    local bActive = self:HasKeyboard()

    for key, method in pairs(KEYS) do
        local bDown = input.IsKeyDown(key)

        if ( bActive and bDown and !self.keyDown[key] ) then
            self[method](self)
        end

        self.keyDown[key] = bDown
    end
end

--- Moves the keyboard to a row and scrolls it into view below the bar.
---@realm client
---@param row Panel|nil
function PANEL:FocusRow(row)
    if ( IsValid(self.focusedRow) ) then
        self.focusedRow:SetFocused(false)
    end

    self.focusedRow = IsValid(row) and row or nil
    if ( !self.focusedRow ) then return end

    row:SetFocused(true)
end

--- Scrolls the page so a row sits clear of the bar.
---@realm client
---@param row Panel
function PANEL:ScrollToRow(row)
    local canvas = self.page:GetCanvas()
    local _, y = canvas:GetChildPosition(row)
    local scroll = self.page:GetScrollY()
    local top = scroll + self.bar:GetTall()
    local bottom = scroll + self.page:GetTall()

    if ( y < top ) then
        self.page:GlideTo(y - self.bar:GetTall() - ScreenScale(2))
    elseif ( y + row.headTall > bottom ) then
        self.page:GlideTo(y + row.headTall - self.page:GetTall() + ScreenScale(4))
    end
end

--- Moves the keyboard one row down or up.
---@realm client
---@param step number
function PANEL:StepFocus(step)
    local rows = self.feed:GetRowsInOrder()
    if ( #rows == 0 ) then return end

    local index = 0
    for i = 1, #rows do
        if ( rows[i] == self.focusedRow ) then
            index = i
            break
        end
    end

    index = math.Clamp(index == 0 and ( step > 0 and 1 or #rows ) or ( index + step ), 1, #rows)

    self:FocusRow(rows[index])
    self:ScrollToRow(rows[index])
    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER, 0.5)
end

--- Moves the keyboard to the next row.
---@realm client
function PANEL:FocusNext()
    self:StepFocus(1)
end

--- Moves the keyboard to the previous row.
---@realm client
function PANEL:FocusPrevious()
    self:StepFocus(-1)
end

--- Opens or closes the row the keyboard is on.
---@realm client
function PANEL:ToggleFocused()
    if ( !IsValid(self.focusedRow) ) then return end

    self.focusedRow:Toggle()
end

--- Puts the cursor in the search field.
---@realm client
function PANEL:FocusSearch()
    self.page:GlideTo(0)
    self.toolbar.searchEntry:RequestFocus()
end

function PANEL:PerformLayout(width, height)
    self.page:SetSize(width, height)
end

function PANEL:Think()
    kit.ApplyReveal(self)

    self:CheckTimeout()
    self:HandleKeys()
    self:PlaceBar()
    self:RefreshState()

    if ( RealTime() >= self.nextStats ) then
        self:RequestStats()
    end

    if ( !self:GetHold() and #self.pending > 0 ) then
        self:Resume()
    end
end

vgui.Register("marauth.admin.section.logs", PANEL, "EditablePanel")
