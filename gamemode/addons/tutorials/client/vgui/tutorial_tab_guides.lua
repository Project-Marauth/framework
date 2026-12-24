--- One sub-page of the Tutorials tab: a list of guides beside the open guide's checklist, folding to a drill-down on narrow panes. It refreshes in place, so a sync never loses the list's scroll or tears down the open checklist.
---@realm client

local kit = marauth.kit

---@class marauth.tutorial.row : marauth.kit.row
--- A guide's list row: the kit row with the guide's progress drawn along its bottom hairline.
local ROW = {}

--- Status tags the All guides page shows on a row, keyed by guide status.
local ROW_TAGS = {
    focused = { text = "tutorials.tag.focused" },
    complete = { text = "tutorials.tag.done", accent = MARAUTH_COLOR_SUCCESS },
    abandoned = { text = "tutorials.tag.abandoned", accent = MARAUTH_COLOR_WHITE_40 },
}

--- Binds a described guide: its name, a line saying where it stands, its step count, and on request a status tag.
---@realm client
---@param guide table A guide from `marauth.tutorial.ui:Describe`.
---@param bShowStatus boolean Whether to tag the row with the guide's status.
---@param previousFraction? number The fraction the row showed before a refresh, so the line eases from there.
function ROW:SetGuide(guide, bShowStatus, previousFraction)
    local ui = marauth.tutorial.ui
    local accent = guide.status == ui.STATUS_ABANDONED and MARAUTH_COLOR_WHITE_60 or nil

    self:SetInfo(marauth.language:Translate(guide.def.Name or guide.id), ui:GetSummary(guide), accent)
    self:SetMeta(guide.done .. "/" .. guide.total)

    self.fraction = guide.total > 0 and guide.done / guide.total or 0
    self.shownFraction = previousFraction or 0
    self.lineColor = guide.status == ui.STATUS_COMPLETE and MARAUTH_COLOR_WHITE_40 or MARAUTH_COLOR_WHITE_60

    local tag = bShowStatus and ROW_TAGS[guide.status]
    if ( !tag ) then return end

    local panel = vgui.Create("marauth.kit.tag")
    panel:SetTag(marauth.language:Get(tag.text), tag.accent)
    self:AddTrailing(panel)
end

--- The fraction the progress line has eased to.
---@realm client
---@return number
function ROW:GetShownFraction()
    return self.shownFraction or 0
end

function ROW:PaintOver(width, height)
    self.shownFraction = kit.Damp(self.shownFraction or 0, self.fraction or 0, MARAUTH_KIT_DAMP_SMOOTH)

    local fill = math.floor(width * self.shownFraction)
    if ( fill <= 0 ) then return end

    marauth.render.Draw(0, 0, height - 1, fill, 1, self.lineColor or MARAUTH_COLOR_WHITE_60)
end

vgui.Register("marauth.tutorial.row", ROW, "marauth.kit.row")

---@class marauth.tutorial.guides : EditablePanel
--- A sub-page: the guides that live on it, grouped into sections, and the open guide's checklist, which the tab builds. On a wide pane the first guide opens on its own so the checklist side is never blank.
local PAGE = {}

--- Empty states per sub-page, shown across the whole page when it has no guides.
local EMPTY_TEXT = {
    active = { "tutorials.empty.active.title", "tutorials.empty.active.body" },
    completed = { "tutorials.empty.completed.title", "tutorials.empty.completed.body" },
    all = { "tutorials.empty.all.title", "tutorials.empty.all.body" },
}

--- Binds the page to its tab and sub-page and builds it.
---@realm client
---@param tab Panel The `marauth.tab.tutorials` panel.
---@param pageID string One of the `marauth.tutorial.ui.PAGE_*` ids.
function PAGE:Setup(tab, pageID)
    self.tab = tab
    self.pageID = pageID
    self.rows = {}
    self.order = {}
    self.listed = {}
    self.fractions = {}
    self.bOpen = false

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetEmptyText(marauth.language:Get("tutorials.split.empty.title"), marauth.language:Get("tutorials.split.empty.body"))

    self.split.OnDetailClosed = function()
        self:OnGuideClosed()
    end

    self.empty = self:Add("marauth.kit.page")
    self.empty:Dock(FILL)
    self.empty:SetVisible(false)

    self:Populate(false)
end

--- Rebuilds the list from the tab's guides and, in place, the open checklist. A guide that left the page closes; on a wide pane the next one opens in its place.
---@realm client
---@param bInPlace boolean Keep scroll offsets and skip the reveal, for a live refresh.
function PAGE:Populate(bInPlace)
    local guides = self.tab:GetGuidesFor(self.pageID)

    if ( #guides == 0 ) then
        self:ShowEmpty()
        return
    end

    self:HideEmpty()
    self:PopulateList(guides, bInPlace)

    if ( !self.selectedID ) then return end

    if ( !self.listed[self.selectedID] ) then
        self:OnSelectedGone()
    elseif ( bInPlace and self.bOpen ) then
        self:RefreshGuide()
    end
end

--- Swaps the split for the page's empty state.
---@realm client
function PAGE:ShowEmpty()
    self.rows = {}
    self.order = {}
    self.listed = {}
    self.selectedID = nil
    self.bOpen = false

    self.split:SetVisible(false)
    self.empty:SetVisible(true)

    if ( self.bEmptyBuilt ) then return end

    local text = EMPTY_TEXT[self.pageID] or EMPTY_TEXT.all
    self.empty:Reset()
    self.empty:Empty(marauth.language:Get(text[1]), marauth.language:Get(text[2]))
    self.bEmptyBuilt = true
end

--- Brings the split back once the page has guides again.
---@realm client
function PAGE:HideEmpty()
    if ( self.split:IsVisible() and !self.empty:IsVisible() ) then return end

    self.empty:SetVisible(false)
    self.split:SetVisible(true)
    self.split:ClearDetail()
    self.bEmptyBuilt = false
    self.bOpen = false
    self:InvalidateLayout()
end

--- Groups a page's guides into list sections: by category, with the focused guide first and abandoned guides last on the in-progress page.
---@realm client
---@param guides table Array of described guides.
---@return table groups Array of { title, guides }.
function PAGE:GroupGuides(guides)
    local ui = marauth.tutorial.ui
    local bActivePage = self.pageID == ui.PAGE_ACTIVE
    local leading, trailing = {}, {}
    local byCategory, categories = {}, {}

    for i = 1, #guides do
        local guide = guides[i]

        if ( bActivePage and guide.status == ui.STATUS_FOCUSED ) then
            leading[#leading + 1] = guide
        elseif ( bActivePage and guide.status == ui.STATUS_ABANDONED ) then
            trailing[#trailing + 1] = guide
        else
            if ( !byCategory[guide.category] ) then
                byCategory[guide.category] = {}
                categories[#categories + 1] = guide.category
            end

            local group = byCategory[guide.category]
            group[#group + 1] = guide
        end
    end

    table.sort(categories, function(a, b)
        return marauth.language:Translate(a) < marauth.language:Translate(b)
    end)

    local groups = {}
    if ( #leading > 0 ) then
        groups[#groups + 1] = { title = "@tutorials.group.focused", guides = leading }
    end

    for i = 1, #categories do
        groups[#groups + 1] = { title = categories[i], guides = byCategory[categories[i]] }
    end

    if ( #trailing > 0 ) then
        groups[#groups + 1] = { title = "@tutorials.group.abandoned", guides = trailing }
    end

    for i = 1, #groups do
        table.sort(groups[i].guides, self.CompareGuides)
    end

    return groups
end

--- Orders guides within a section by name, then id.
---@realm client
---@param a table
---@param b table
---@return boolean
function PAGE.CompareGuides(a, b)
    local nameA, nameB = string.lower(marauth.language:Translate(a.def.Name or a.id)), string.lower(marauth.language:Translate(b.def.Name or b.id))
    if ( nameA == nameB ) then return a.id < b.id end

    return nameA < nameB
end

--- Rebuilds the list's sections and rows.
---@realm client
---@param guides table
---@param bInPlace boolean
function PAGE:PopulateList(guides, bInPlace)
    local list = self.split:GetList()
    local scrollY = list:GetScrollY()

    for id, row in pairs(self.rows) do
        if ( IsValid(row) ) then
            self.fractions[id] = row:GetShownFraction()
        end
    end

    list:Reset(bInPlace)
    self.rows = {}
    self.order = {}
    self.listed = {}

    local groups = self:GroupGuides(guides)
    for i = 1, #groups do
        local group = groups[i]
        list:Section(marauth.language:Translate(group.title), { trailing = tostring(#group.guides) })

        for j = 1, #group.guides do
            self:AddGuideRow(list, group.guides[j], bInPlace)
        end
    end

    if ( !bInPlace ) then return end

    self:Settle(list)
    list:InvalidateLayout(true)
    list:JumpTo(scrollY)
end

--- Adds one guide's row to the list.
---@realm client
---@param list Panel
---@param guide table
---@param bInPlace boolean
function PAGE:AddGuideRow(list, guide, bInPlace)
    local row = list:Add("marauth.tutorial.row")
    row:Dock(TOP)
    row:SetGuide(guide, self.pageID == marauth.tutorial.ui.PAGE_ALL, bInPlace and self.fractions[guide.id] or 0)
    row:SetSelected(guide.id == self.selectedID)
    row:SetClickable(true)
    row.guideID = guide.id

    row.DoClick = function(this)
        self:OpenGuide(this.guideID)
    end

    kit.Stamp(list, row)

    self.rows[guide.id] = row
    self.order[#self.order + 1] = guide.id
    self.listed[guide.id] = true
end

--- Lands every element of a rebuilt scroll page at once, so an in-place refresh does not replay the reveal cascade.
---@realm client
---@param scroll Panel A `marauth.kit.page`.
function PAGE:Settle(scroll)
    for _, child in ipairs(scroll:GetCanvas():GetChildren()) do
        child.fRevealStart = nil
    end
end

--- Whether a guide is listed on this page.
---@realm client
---@param tid string
---@return boolean
function PAGE:HasGuide(tid)
    return self.listed[tid] == true
end

--- Opens a guide's checklist and marks its row. Opening the guide that is already open does nothing.
---@realm client
---@param tid string
function PAGE:OpenGuide(tid)
    if ( !self.listed[tid] ) then return end
    if ( self.bOpen and self.selectedID == tid ) then return end

    self.selectedID = tid
    self.bOpen = true
    self.tab:OnGuideOpened(tid)

    for id, row in pairs(self.rows) do
        row:SetSelected(id == tid)
    end

    self.split:ShowDetail(function(detail)
        self.tab:BuildChecklist(detail, tid, self)
    end)
end

--- Re-runs the open checklist with fresh data, keeping its scroll offset and skipping the reveal.
---@realm client
function PAGE:RefreshGuide()
    local detail = self.split:GetDetail()
    local scrollY = detail:GetScrollY()

    self.split:RefreshDetail()
    self:Settle(detail)
    detail:InvalidateLayout(true)
    detail:JumpTo(scrollY)
end

--- Called when the open guide no longer belongs here: a narrow pane slides back to the list, a wide one opens the next guide.
---@realm client
function PAGE:OnSelectedGone()
    self.selectedID = nil
    self.bOpen = false

    if ( self.split:IsCompact() ) then
        self.split:CloseDetail()
        return
    end

    self.split:ClearDetail()
    self:OpenFirst()
end

--- Called when the narrow pane's back link closes the checklist.
---@realm client
function PAGE:OnGuideClosed()
    self.selectedID = nil
    self.bOpen = false

    for _, row in pairs(self.rows) do
        row:SetSelected(false)
    end
end

--- Opens the first listed guide.
---@realm client
function PAGE:OpenFirst()
    local first = self.order[1]
    if ( !first ) then return end

    self:OpenGuide(first)
end

--- The fraction a guide's progress rail showed last, so a rebuilt rail eases from it instead of from empty.
---@realm client
---@param tid string
---@return number
function PAGE:GetRailFraction(tid)
    return self.railFractions and self.railFractions[tid] or 0
end

--- Remembers the fraction a guide's progress rail is heading to.
---@realm client
---@param tid string
---@param fraction number
function PAGE:SetRailFraction(tid, fraction)
    self.railFractions = self.railFractions or {}
    self.railFractions[tid] = fraction
end

function PAGE:PerformLayout(width, height)
    if ( self.bOpen or #self.order == 0 or kit.IsCompact(width) ) then return end

    self:OpenFirst()
end

vgui.Register("marauth.tutorial.guides", PAGE, "EditablePanel")
