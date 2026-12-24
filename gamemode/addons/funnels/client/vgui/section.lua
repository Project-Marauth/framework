--- The Funnels section of the admin panel. Along the top, the cohort the numbers cover: balance version, faction, whether staff and characters tracked from partway through count, plus refresh and export. On the left, the schema's funnels or, under the other chips, every milestone recorded, searchable; on the right, the funnel worked step by step, or the milestone in full. Registered by `shared/hooks.lua` only while the schema has funnels on.
---@realm client

local funnels = marauth.funnels
local kit = marauth.kit

local FILTERS = {
    { id = "funnels", name = "@funnels.filter.funnels", color = MARAUTH_COLOR_WHITE, description = "@funnels.filter.funnels.description" },
}

for i = 1, #funnels.categories do
    local category = funnels.categories[i]
    FILTERS[#FILTERS + 1] = { id = category.id, name = category.name, color = MARAUTH_COLOR_WHITE_70 }
end

-- How far a median may sit from its target, as a fraction of the target, and still read as on target.
local TARGET_MARGIN = 0.15

local ViewBase = baseclass.Get("marauth.admin.listview")

--- Translates a phrase key with arguments.
---@realm client
---@param key string Key under `funnels.`.
---@param ... any
---@return string text
local function L(key, ...)
    return marauth.language:Get("funnels." .. key, ...)
end

--- "42 of 120 · 35%".
---@realm client
---@param count number
---@param total number
---@return string text
local function share(count, total)
    if ( total <= 0 ) then return L("share.none", count) end

    return L("share", string.Comma(count), string.Comma(total), math.Round(count / total * 100))
end

--- A milestone subject as a word, for tags and eyebrows.
---@realm client
---@param subject string
---@return string word
local function subjectWord(subject)
    return subject == MARAUTH_FUNNELS_SUBJECT_ACCOUNT and L("subject.account") or L("subject.character")
end

--- How a median compares with a target, as a line and a colour.
---@realm client
---@param median number Seconds.
---@param target number Hours.
---@return string text
---@return Color color
local function targetVerdict(median, target)
    local goal = target * 3600
    local difference = median - goal

    if ( math.abs(difference) <= goal * TARGET_MARGIN ) then
        return L("target.on", funnels:FormatPlayTime(goal)), MARAUTH_COLOR_SUCCESS
    end

    if ( difference > 0 ) then
        return L("target.slow", funnels:FormatPlayTime(goal), funnels:FormatPlayTime(difference)), MARAUTH_COLOR_WARNING
    end

    return L("target.fast", funnels:FormatPlayTime(goal), funnels:FormatPlayTime(-difference)), MARAUTH_COLOR_INFO
end

---@class marauth.funnels.section : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.filter = "funnels"

    self.split:SetEmptyText(L("split.empty.title"), L("split.empty.body"))

    self:BuildControls()

    self:AddAction(L("action.refresh"), function()
        funnels.details = {}
        funnels:RequestReport(true)
        self:Populate(false)
    end, { tip = L("action.refresh"), tipBody = L("action.refresh.body") })

    self:AddAction(L("action.export"), function()
        local path = funnels:Export()

        if ( path ) then
            marauth.notifications:Add(L("export.done", "data/" .. path), 8, MARAUTH_TYPE_INFO)
        else
            marauth.notifications:Add(L("export.failed"), 5, MARAUTH_TYPE_INFO)
        end
    end, { tip = L("action.export"), tipBody = L("action.export.body") })

    kit.Tip(self.status, L("status.tip.title"), L("status.tip.body"))

    self:SetupSearch(L("search.placeholder"), L("search.body"))
    self:SetupFilters(FILTERS)
    self:FinishHeader()
    self:ListenFor("OnFunnelsReport")
    self:ListenFor("OnFunnelsMilestone")

    funnels:RequestReport()
    self:Populate(true)
end

--- Builds the cohort controls into the action row.
---@realm client
function PANEL:BuildControls()
    local version = vgui.Create("marauth.kit.dropdown")
    version.OnValueChanged = function(_, id)
        funnels:SetFilter("version", id)
        self:Populate(false)
    end
    kit.Tip(version, L("control.version"), L("control.version.body"))
    self.versionControl = self:AddControl(L("control.version"), version)
    self.versionDropdown = version

    local faction = vgui.Create("marauth.kit.dropdown")
    faction.OnValueChanged = function(_, id)
        funnels:SetFilter("faction", id)
        self:Populate(false)
    end
    kit.Tip(faction, L("control.faction"), L("control.faction.body"))
    self.factionControl = self:AddControl(L("control.faction"), faction)
    self.factionDropdown = faction

    local staff = vgui.Create("marauth.kit.toggle")
    staff:SetValue(funnels.filter.bStaff == true, true)
    staff.OnValueChanged = function(_, bValue)
        funnels:SetFilter("bStaff", bValue == true)
        self:Populate(false)
    end
    kit.Tip(staff, L("control.staff"), L("control.staff.body"))
    self:AddControl(L("control.staff"), staff)

    local earlier = vgui.Create("marauth.kit.toggle")
    earlier:SetValue(funnels.filter.bEarlier == true, true)
    earlier.OnValueChanged = function(_, bValue)
        funnels:SetFilter("bEarlier", bValue == true)
        self:Populate(false)
    end
    kit.Tip(earlier, L("control.earlier"), L("control.earlier.body"))
    self:AddControl(L("control.earlier"), earlier)

    self:RefreshChoices()
end

--- Adds one captioned control to the action row.
---@realm client
---@param caption string
---@param control Panel
---@return Panel holder
function PANEL:AddControl(caption, control)
    local holder = self.actions:Add("marauth.funnels.control")
    holder:SetCaption(caption)
    holder:SetControl(control)

    return holder
end

--- Fills the version and faction lists from the latest report, keeping what is picked.
---@realm client
function PANEL:RefreshChoices()
    local report = funnels.report
    local versions = { { id = "", name = L("control.version.all") } }
    local factions = { { id = "", name = L("control.faction.all") } }

    if ( istable(report) ) then
        for i = 1, #report.versions do
            local version = report.versions[i]
            local name = version == report.version and L("control.version.current", version) or version
            versions[#versions + 1] = { id = version, name = name }
        end

        for i = 1, #report.factions do
            local id = report.factions[i]
            local faction = marauth.faction:Get(id)
            local name = istable(faction) and isstring(faction.name) and marauth.language:Translate(faction.name) or id
            factions[#factions + 1] = { id = id, name = name }
        end
    end

    self.versionDropdown:SetChoices(versions)
    self.versionDropdown:SetValue(funnels.filter.version or "", true)
    self.factionDropdown:SetChoices(factions)
    self.factionDropdown:SetValue(funnels.filter.faction or "", true)

    self.versionControl:Fit()
    self.factionControl:Fit()
    self.actions:InvalidateLayout()
end

--- The list for the active chip: funnels, or the report's milestones in that category. Built once per report and chip, since `FindEntry` asks for it on every lookup.
---@realm client
---@return table entries
function PANEL:GetEntries()
    local report = funnels.report
    local stamp = ( istable(report) and report.generatedAt or 0 ) .. "|" .. ( istable(report) and report.key or "" ) .. "|" .. self.filter

    if ( self.entriesStamp == stamp and self.entries ) then return self.entries end

    local entries = {}

    if ( self.filter == "funnels" ) then
        for _, def in ipairs(funnels:GetFunnels()) do
            entries[#entries + 1] = { kind = "funnel", def = def, name = marauth.language:Translate(def.name) }
        end
    elseif ( istable(report) ) then
        for i = 1, #report.milestones do
            local milestone = report.milestones[i]
            local name, category = funnels:DescribeMilestone(milestone.id)

            if ( category == self.filter ) then
                entries[#entries + 1] = { kind = "milestone", milestone = milestone, name = name }
            end
        end
    end

    self.entries = entries
    self.entriesStamp = stamp

    return entries
end

function PANEL:GetEntryKey(entry)
    if ( entry.kind == "funnel" ) then return "funnel|" .. entry.def.id end

    return "milestone|" .. entry.milestone.subject .. "|" .. entry.milestone.id
end

function PANEL:MatchesSearch(entry)
    if ( self.search == "" ) then return true end

    local id = entry.kind == "funnel" and entry.def.id or entry.milestone.id
    local haystack = string.lower(entry.name .. " " .. id)

    return string.find(haystack, self.search, 1, true) != nil
end

function PANEL:BuildRow(entry)
    local report = funnels.report

    if ( entry.kind == "funnel" ) then
        local def = entry.def
        local result = istable(report) and report.funnels[def.id] or nil
        local secondary = L("row.funnel.steps", #def.steps)

        if ( result and result.total > 0 and result.steps[#def.steps] ) then
            secondary = L("row.funnel.summary", #def.steps, math.Round(result.steps[#def.steps].reached / result.total * 100))
        end

        return self:AddRow(entry.name, secondary, {
            tag = def.subject == MARAUTH_FUNNELS_SUBJECT_ACCOUNT and subjectWord(def.subject) or nil,
            tip = entry.name,
            tipBody = def.description != "" and marauth.language:Translate(def.description) or def.id,
        })
    end

    local milestone = entry.milestone

    return self:AddRow(entry.name, L("row.milestone", string.Comma(milestone.n), funnels:FormatPlayTime(milestone.mean)), {
        tag = milestone.subject == MARAUTH_FUNNELS_SUBJECT_ACCOUNT and subjectWord(milestone.subject) or nil,
        tip = entry.name,
        tipBody = milestone.id,
    })
end

--- Selects an entry, and for a milestone asks for its full detail.
---@realm client
---@param key string
function PANEL:SelectEntry(key)
    ViewBase.SelectEntry(self, key)

    local entry = self:FindEntry(key)
    if ( entry and entry.kind == "milestone" ) then
        funnels:RequestMilestone(entry.milestone.subject, entry.milestone.id)
    end
end

function PANEL:BuildDetail(page, entry)
    if ( entry.kind == "funnel" ) then
        self:BuildFunnelDetail(page, entry.def)
    else
        self:BuildMilestoneDetail(page, entry)
    end
end

--- The label of a play time bracket: in full, or short enough to sit under a column.
---@realm client
---@param index number
---@param edges table Hours.
---@param bShort? boolean
---@return string label
local function bracketLabel(index, edges, bShort)
    local prefix = bShort and "bracket.short." or "bracket."

    if ( index == 1 ) then return L(prefix .. "under", edges[1]) end
    if ( index > #edges ) then return L(prefix .. "over", edges[#edges]) end

    return L(prefix .. "between", edges[index - 1], edges[index])
end

--- A funnel: headline figures, where the cohort drops off, how long each step takes, then each step in words.
---@realm client
---@param page Panel
---@param def table
function PANEL:BuildFunnelDetail(page, def)
    local description = def.description != "" and marauth.language:Translate(def.description) or nil
    page:Hero(marauth.language:Translate(def.name), L("detail.funnel.eyebrow", subjectWord(def.subject)), description)

    local report = funnels.report
    local result = istable(report) and report.funnels[def.id] or nil

    if ( !result ) then
        page:Empty(L("loading.title"), L("loading.body"))
        return
    end

    local total = result.total

    if ( total == 0 ) then
        page:Detail(L("detail.cohort"), L("count." .. def.subject, string.Comma(total)))
        page:Empty(L("detail.funnel.empty.title"), L("detail.funnel.empty.body"))
        return
    end

    local rows, ranges = {}, {}
    local drop, dropAt = 0, nil
    local previous = total

    for i = 1, #def.steps do
        local step = def.steps[i]
        local stats = result.steps[i]
        if ( !stats ) then continue end

        local name = funnels:DescribeStep(step)
        rows[#rows + 1] = { label = name, reached = stats.reached, previous = previous, any = stats.any, waiting = stats.waiting, subject = def.subject }
        ranges[#ranges + 1] = { label = ( #ranges + 1 ) .. "  " .. name, summary = stats.time, target = step.target and step.target * 3600 or nil }

        if ( i > 1 and previous > 0 and ( previous - stats.reached ) / previous > drop ) then
            drop = ( previous - stats.reached ) / previous
            dropAt = name
        end

        previous = stats.reached
    end

    local last = result.steps[#def.steps]
    local tiles = {
        { caption = L("tile.cohort"), value = string.Comma(total), sub = L("tile.cohort." .. def.subject) },
        { caption = L("tile.finished"), value = math.Round(( last and last.reached or 0 ) / total * 100) .. "%", sub = L("tile.finished.sub", string.Comma(last and last.reached or 0), string.Comma(total)) },
        { caption = L("tile.finish.time"), value = last and last.time.n > 0 and funnels:FormatPlayTime(last.time.median) or "-", sub = L("tile.finish.time.sub") },
    }

    if ( dropAt ) then
        tiles[#tiles + 1] = { caption = L("tile.drop"), value = L("tile.drop.value", math.Round(drop * 100)), sub = L("tile.drop.sub", dropAt) }
    else
        tiles[#tiles + 1] = { caption = L("tile.drop"), value = L("tile.drop.none") }
    end

    funnels:AddChart(page, "marauth.funnels.chart.tiles"):SetCells(tiles)

    if ( total < report.smallSample ) then
        page:Body(L("detail.small", report.smallSample), MARAUTH_COLOR_WARNING, "marauth.kit.small")
    end

    page:Section(L("chart.dropoff"))
    page:Body(L("chart.dropoff.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
    funnels:AddChart(page, "marauth.funnels.chart.steps"):SetData({ total = total, rows = rows })

    page:Section(L("chart.times"))
    page:Body(L("chart.times.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
    funnels:AddChart(page, "marauth.funnels.chart.ranges"):SetData(ranges)

    page:Section(L("chart.steps"))

    for i = 1, #def.steps do
        local step = def.steps[i]
        local stats = result.steps[i]
        if ( !stats ) then continue end

        page:Detail(i .. "  " .. funnels:DescribeStep(step), share(stats.reached, total), MARAUTH_COLOR_WHITE)

        local time = stats.time
        if ( time.n > 0 ) then
            page:Detail(L("detail.median"), L("range.median", funnels:FormatPlayTime(time.median), funnels:FormatPlayTime(time.p25), funnels:FormatPlayTime(time.p75)))
        end

        if ( stats.gap and stats.gap.n > 0 ) then
            page:Detail(L("detail.gap"), funnels:FormatPlayTime(stats.gap.median))
        end

        if ( step.target ) then
            if ( time.n > 0 ) then
                page:Detail(L("detail.target"), targetVerdict(time.median, step.target))
            else
                page:Detail(L("detail.target"), funnels:FormatPlayTime(step.target * 3600))
            end
        end

        local waiting = stats.waiting
        if ( waiting.active + waiting.stalled + waiting.gone > 0 ) then
            local line = def.subject == MARAUTH_FUNNELS_SUBJECT_CHARACTER and L("detail.waiting.character", waiting.active, waiting.stalled, waiting.gone) or L("detail.waiting.account", waiting.active, waiting.stalled)
            page:Detail(L("detail.waiting"), line, waiting.stalled > waiting.active and MARAUTH_COLOR_WARNING or nil)
        end

        if ( stats.any > stats.reached ) then
            page:Detail(L("detail.any"), L("detail.any.value", string.Comma(stats.any)), MARAUTH_COLOR_WHITE_50)
        end

        if ( stats.reached > 0 and stats.reached < report.smallSample ) then
            page:Body(L("detail.step.small"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        end
    end
end

--- A milestone in full: headline figures, the share that has it by hours played, the brackets, the balance versions side by side, then the figures in words.
---@realm client
---@param page Panel
---@param entry table
function PANEL:BuildMilestoneDetail(page, entry)
    local milestone = entry.milestone
    local _, category = funnels:DescribeMilestone(milestone.id)
    local categoryName = category

    for i = 1, #funnels.categories do
        if ( funnels.categories[i].id == category ) then
            categoryName = marauth.language:Translate(funnels.categories[i].name)
        end
    end

    page:Hero(entry.name, L("detail.milestone.eyebrow", categoryName, subjectWord(milestone.subject)), milestone.id)

    local report = funnels.report
    local total = istable(report) and report.totals[milestone.subject] or 0
    local smallSample = istable(report) and report.smallSample or 5
    local detail = funnels:GetMilestoneDetail(milestone.subject, milestone.id)
    local time = detail and detail.time or { n = 0 }

    local tiles = {
        { caption = L("tile.reached"), value = total > 0 and ( math.Round(math.min(1, milestone.n / total) * 100) .. "%" ) or string.Comma(milestone.n), sub = L("tile.reached.sub", string.Comma(milestone.n), string.Comma(total)) },
        { caption = L("tile.median"), value = time.n > 0 and funnels:FormatPlayTime(time.median) or "-", sub = L("tile.median.sub") },
        { caption = L("tile.middle"), value = time.n > 0 and L("range", funnels:FormatPlayTime(time.p25), funnels:FormatPlayTime(time.p75)) or "-", sub = L("tile.middle.sub") },
    }

    if ( detail and detail.repeats >= 1.05 ) then
        tiles[#tiles + 1] = { caption = L("tile.repeats"), value = string.format("%.1f", detail.repeats), sub = L("tile.repeats.sub") }
    end

    funnels:AddChart(page, "marauth.funnels.chart.tiles"):SetCells(tiles)

    if ( milestone.n < smallSample ) then
        page:Body(L("detail.step.small"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    end

    if ( !detail ) then
        page:Body(L("detail.reading"), MARAUTH_COLOR_WHITE_50)
        return
    end

    if ( time.n == 0 ) then
        page:Section(L("detail.how"))
        page:Body(L("detail.none"), MARAUTH_COLOR_WHITE_50)
        return
    end

    if ( istable(detail.curve) and #detail.curve >= 2 ) then
        page:Section(L("chart.curve"))
        page:Body(L("chart.curve.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")
        funnels:AddChart(page, "marauth.funnels.chart.curve"):SetData({ points = detail.curve, n = time.n, total = math.max(total, time.n), median = time.median })
    end

    page:Section(L("detail.brackets"))
    page:Body(L("chart.brackets.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    local bars = {}
    for i = 1, #detail.brackets do
        bars[i] = { label = bracketLabel(i, detail.bracketEdges, true), name = bracketLabel(i, detail.bracketEdges), value = detail.brackets[i] }
    end

    funnels:AddChart(page, "marauth.funnels.chart.columns"):SetData(bars)

    if ( #detail.versions > 1 ) then
        page:Section(L("detail.versions"))
        page:Body(L("chart.versions.body"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

        local highlight = detail.versions[#detail.versions].version
        for i = 1, #detail.versions do
            if ( istable(report) and detail.versions[i].version == report.version ) then
                highlight = report.version
            end
        end

        local rows = {}
        for i = 1, #detail.versions do
            local version = detail.versions[i]
            local label = istable(report) and version.version == report.version and L("control.version.current", version.version) or version.version

            rows[#rows + 1] = { label = L("detail.versions.name", label), summary = version, bMuted = version.version != highlight }
        end

        funnels:AddChart(page, "marauth.funnels.chart.ranges"):SetData(rows)
    end

    page:Section(L("detail.how"))
    page:Detail(L("detail.reached"), share(milestone.n, total))
    page:Detail(L("detail.median"), funnels:FormatPlayTime(time.median))
    page:Detail(L("detail.middle"), L("range", funnels:FormatPlayTime(time.p25), funnels:FormatPlayTime(time.p75)))
    page:Detail(L("detail.fastest"), funnels:FormatPlayTime(time.min))
    page:Detail(L("detail.slowest"), funnels:FormatPlayTime(time.max))
    page:Detail(L("detail.mean"), funnels:FormatPlayTime(time.mean))

    if ( detail.repeats >= 1.05 ) then
        page:Detail(L("detail.repeats"), L("detail.repeats.value", string.format("%.1f", detail.repeats)))
    end

    if ( detail.held > 0 ) then
        page:Detail(L("detail.held"), L("detail.held.value", string.Comma(detail.held)), MARAUTH_COLOR_WHITE_50)
    end

    for i = 1, #detail.versions do
        local version = detail.versions[i]
        local value = L("detail.versions.value", funnels:FormatPlayTime(version.median), string.Comma(version.n))

        page:Detail(L("detail.versions.name", version.version), value, istable(report) and version.version == report.version and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_60)
    end
end

--- Refreshes the list and the open entry when a report arrives, and only the open milestone when its detail does.
---@realm client
---@param event string
---@param subject? string
---@param id? string
function PANEL:OnListenedEvent(event, subject, id)
    if ( event == "OnFunnelsReport" ) then
        self:RefreshChoices()
        self:Populate(false)

        local entry = self:FindEntry(self.selectedKey)
        if ( entry and entry.kind == "milestone" ) then
            funnels:RequestMilestone(entry.milestone.subject, entry.milestone.id)
        end

        return
    end

    local entry = self:FindEntry(self.selectedKey)
    if ( !entry or entry.kind != "milestone" ) then return end
    if ( entry.milestone.subject != subject or entry.milestone.id != id ) then return end

    self:RefreshDetail()
end

function PANEL:GetEmptyText()
    if ( !istable(funnels.report) ) then
        return L("loading.title"), L("loading.body")
    end

    if ( self.search != "" ) then
        return L("nomatch.title"), L("nomatch.body")
    end

    if ( self.filter == "funnels" ) then
        return L("empty.funnels.title"), L("empty.funnels.body")
    end

    return L("empty.milestones.title"), L("empty.milestones.body")
end

--- Rewrites the state header: loading, or the cohort the numbers cover.
---@realm client
function PANEL:RefreshStatus()
    local report = funnels.report

    if ( !istable(report) ) then
        self.status:SetInfo(L("status.loading"), MARAUTH_COLOR_WARNING, L("status.loading.body"))
        self.status:SetPulse(true)
        return
    end

    local filter = funnels.filter
    local body = L(filter.bEarlier and "status.body.earlier" or "status.body.fresh") .. " " .. L(filter.bStaff and "status.body.staff" or "status.body.nostaff")
    local meta = L("status.meta", string.Comma(report.totals.character or 0), string.Comma(report.totals.account or 0), filter.version or L("status.meta.allversions"), report.version)

    if ( report.bSimulated ) then
        self.status:SetInfo(L("status.simulated"), MARAUTH_COLOR_WARNING, L("status.simulated.body") .. " " .. body, meta)
        self.status:SetPulse(funnels.bLoading == true)
        return
    end

    self.status:SetInfo(L("status.title"), funnels.bLoading and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_SUCCESS, body, meta)
    self.status:SetPulse(funnels.bLoading == true)
end

function PANEL:GetCount()
    return table.Count(funnels.funnels)
end

--- Re-filters when a chip is picked, from a fresh list.
---@realm client
---@param id string
function PANEL:SetFilter(id)
    self.entries = nil
    ViewBase.SetFilter(self, id)
end

vgui.Register("marauth.funnels.section", PANEL, "marauth.admin.listview")
