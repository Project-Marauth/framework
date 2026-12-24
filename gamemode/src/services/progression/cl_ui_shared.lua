--- Shared pieces of the Progression tab, built on the menu kit: number formatting the tab and the HUD share, the list row that draws its progress along its hairline, the career rung with its requirement marks, the detail header with its level numeral, and `marauth.progression.page`, the list-beside-detail page every view definition is shown in.
---@realm client

local kit = marauth.kit
local ui = marauth.progression.ui

--- Tint for rungs, tiers and milestones not yet reached. A kit row replaces its accent's alpha when it paints, so dimming has to come from the colour itself.
ui.DIM = Color(120, 120, 120)

--- Last fill per row or rail identity ("skills.cooking"), so a bar eases from what the player saw last instead of from empty when the tab is rebuilt. Bounded by the size of the registries.
ui.fractionMemory = ui.fractionMemory or {}

--- Uppercases and letterspaces text with the framework's shared treatment.
---@realm client
---@param text string
---@return string spaced
function ui.Spaced(text)
    return marauth.typography.LetterSpace(text)
end

--- Formats a whole number with thousands separators, because an experience total in the millions is unreadable without them and the curve reaches eight figures.
---@realm client
---@param value number
---@return string
function ui.Number(value)
    return string.Comma(math.floor(tonumber(value) or 0))
end

--- Formats a remaining duration: `m:ss` under an hour, `2h 05m` under a day, `3d 4h` beyond.
---@realm client
---@param seconds number
---@return string
function ui.Duration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))

    if ( seconds >= 86400 ) then
        return marauth.language:Get("progression.duration.days", math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600))
    end

    if ( seconds >= 3600 ) then
        return marauth.language:Get("progression.duration.hours", math.floor(seconds / 3600), string.format("%02d", math.floor(seconds % 3600 / 60)))
    end

    return marauth.language:Get("progression.duration.minutes", math.floor(seconds / 60), string.format("%02d", seconds % 60))
end

--- The local player's loaded character, or nil.
---@realm client
---@return table|nil character
function ui.GetCharacter()
    if ( !IsValid(marauth.client) ) then return nil end

    local character = marauth.client:GetCharacter()

    return istable(character) and character or nil
end

--- The views that have something to show, in strip order.
---@realm client
---@return table views Array of view definitions from `marauth.progression.ui.views`.
function ui.GetAvailableViews()
    local views = {}

    for _, view in pairs(ui.views) do
        if ( isfunction(view.IsAvailable) and !view:IsAvailable() ) then continue end

        views[#views + 1] = view
    end

    table.sort(views, function(a, b)
        if ( ( a.order or 100 ) == ( b.order or 100 ) ) then return a.id < b.id end

        return ( a.order or 100 ) < ( b.order or 100 )
    end)

    return views
end

--- Docks a status tag on a row's right edge.
---@realm client
---@param row Panel A `marauth.kit.row`.
---@param text string
---@param accent? Color
---@return Panel tag
function ui.Tag(row, text, accent)
    local tag = vgui.Create("marauth.kit.tag")
    tag:SetTag(text, accent)

    return row:AddTrailing(tag)
end

--- Docks a progress rail that eases from the fill it showed last under the same key.
---@realm client
---@param parent Panel
---@param key string Identity the fill is remembered under.
---@param fraction number In [0, 1].
---@param caption? string
---@param value? string
---@param accent? Color
---@return Panel rail
function ui.Rail(parent, key, fraction, caption, value, accent)
    local rail = kit.Progress(parent, 0, caption, value, accent)
    rail:SetFraction(ui.fractionMemory[key] or 0, true)
    rail:SetFraction(fraction)

    ui.fractionMemory[key] = fraction

    return rail
end

--- Docks a key and value line whose value counts down to a unix time once a second, reading "Expired" when it runs out. Used for experience boosters, which lapse without the server saying so.
---@realm client
---@param parent Panel
---@param caption string
---@param key string Phrase key taking the remaining time as `{1}` and `...` as `{2}` and on, such as `2x for {1}`.
---@param endTime number Unix timestamp.
---@param ... any Values for `{2}` and on.
---@return Panel detail
function ui.Countdown(parent, caption, key, endTime, ...)
    local detail = kit.Detail(parent, caption, marauth.language:Get(key, ui.Duration(endTime - os.time()), ...), MARAUTH_COLOR_WHITE)
    detail.countdownKey = key
    detail.countdownArgs = { n = select("#", ...), ... }
    detail.countdownEnd = endTime
    detail.Think = ui.ThinkCountdown

    return detail
end

--- `Think` of a countdown line: runs the reveal and rewrites the value when the second changes.
---@realm client
---@param detail Panel
function ui.ThinkCountdown(detail)
    kit.ApplyReveal(detail)

    local now = os.time()
    if ( detail.countdownShown == now ) then return end

    detail.countdownShown = now

    local remaining = detail.countdownEnd - now
    if ( remaining <= 0 ) then
        detail.value = marauth.language:Get("progression.expired")
        detail.color = MARAUTH_COLOR_WHITE_40
        return
    end

    local args = detail.countdownArgs
    detail.value = marauth.language:Get(detail.countdownKey, ui.Duration(remaining), unpack(args, 1, args.n))
end

---@class marauth.progression.entry : marauth.kit.row
--- A list row: the kit row with the entry's progress drawn along its bottom hairline, easing from the fill it showed last.
local ROW = {}

--- Binds an entry. See `marauth.progression.page` for the entry shape.
---@realm client
---@param entry table
---@param previousFraction number Fill to ease from.
function ROW:SetEntry(entry, previousFraction)
    self:SetInfo(entry.primary, entry.secondary, entry.accent)
    self:SetMeta(entry.meta)
    self:SetIcon(entry.icon)

    self.fraction = isnumber(entry.fraction) and math.Clamp(entry.fraction, 0, 1) or nil
    self.shownFraction = previousFraction or 0
    self.lineColor = IsColor(entry.lineColor) and ColorAlpha(entry.lineColor, 200) or MARAUTH_COLOR_WHITE_60

    if ( !istable(entry.tag) ) then return end

    ui.Tag(self, entry.tag.text, entry.tag.accent)
end

--- The fill the progress line has eased to.
---@realm client
---@return number
function ROW:GetShownFraction()
    return self.shownFraction or 0
end

function ROW:PaintOver(width, height)
    if ( !self.fraction ) then return end

    self.shownFraction = kit.Damp(self.shownFraction or 0, self.fraction, MARAUTH_KIT_DAMP_SMOOTH)

    local fill = math.floor(width * self.shownFraction)
    if ( fill <= 0 ) then return end

    marauth.render.Draw(0, 0, height - 1, fill, 1, self.lineColor)
end

vgui.Register("marauth.progression.entry", ROW, "marauth.kit.row")

---@class marauth.progression.rung : marauth.kit.row
--- A rung of a ladder: the kit row with its second line drawn as requirement marks, a filled dot for each requirement met and a ring for each still missing. The second line is reserved with a blank secondary so the row takes its two-line height and the base paints nothing there.
local RUNG = {}

--- Binds the rung's name and requirements.
---@realm client
---@param primary string
---@param requirements table Array of `{ text, bMet }`.
---@param accent? Color Tint of the name.
function RUNG:SetRung(primary, requirements, accent)
    self.requirements = istable(requirements) and requirements or {}
    self:SetInfo(primary, #self.requirements > 0 and " " or nil, accent)
end

function RUNG:PaintOver(width, height)
    local requirements = self.requirements
    if ( !requirements or #requirements == 0 ) then return end

    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local y = math.floor(height * 0.7 + slide)
    local x = self.inset
    local right = width - self.trailingWide - ScreenScale(2)
    local dot = math.max(4, math.floor(ScreenScale(2)))
    local gap = ScreenScale(1.5)

    for i = 1, #requirements do
        local requirement = requirements[i]
        local textWide = kit.TextSize(requirement.text, "marauth.kit.small")

        if ( x + dot + gap + textWide > right ) then
            draw.SimpleText("...", "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return
        end

        if ( requirement.bMet ) then
            marauth.render.DrawCircle(x + dot / 2, y, dot, MARAUTH_COLOR_SUCCESS)
        else
            marauth.render.DrawCircleOutlined(x + dot / 2, y, dot, MARAUTH_COLOR_WHITE_60, 1)
        end

        draw.SimpleText(requirement.text, "marauth.kit.small", x + dot + gap, y, requirement.bMet and MARAUTH_COLOR_WHITE_40 or MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        x = x + dot + gap + textWide + ScreenScale(5)
    end
end

vgui.Register("marauth.progression.rung", RUNG, "marauth.kit.row")

---@class marauth.progression.header : Panel
--- A detail page's heading: a letterspaced eyebrow over the display title on the left, and the level, balance or other headline number as a light oversized numeral on the right, captioned above.
local HEADER = {}

function HEADER:Init()
    self:SetMouseInputEnabled(false)
end

--- Binds the heading.
---@realm client
---@param title string
---@param eyebrow? string
---@param numeral? string|number
---@param caption? string Small caption above the numeral, such as "Level".
---@param accent? Color Tint of the eyebrow.
function HEADER:SetInfo(title, eyebrow, numeral, caption, accent)
    self.title = tostring(title or "")
    self.spacedEyebrow = isstring(eyebrow) and eyebrow != "" and kit.Spaced(eyebrow) or nil
    self.numeral = numeral != nil and tostring(numeral) or nil
    self.spacedCaption = isstring(caption) and caption != "" and kit.Spaced(caption) or nil
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE_40

    local _, titleTall = kit.TextSize("A", "marauth.kit.display")
    local _, numeralTall = kit.TextSize("0", "marauth.kit.numeral")
    local left = titleTall + ( self.spacedEyebrow and ScreenScale(8) or 0 )
    local right = self.numeral and ( numeralTall + ( self.spacedCaption and ScreenScale(5) or 0 ) ) or 0

    self:SetTall(math.ceil(math.max(left, right) + ScreenScale(2)))
end

function HEADER:Think()
    kit.ApplyReveal(self)
end

function HEADER:Paint(width, height)
    local reveal = kit.Reveal(self)
    local slide = ( 1 - reveal ) * ScreenScale(3)
    local numeralWide = 0

    if ( self.numeral ) then
        numeralWide = kit.TextSize(self.numeral, "marauth.kit.numeral")
        draw.SimpleText(self.numeral, "marauth.kit.numeral", width, height + slide, MARAUTH_COLOR_WHITE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)

        if ( self.spacedCaption ) then
            local _, numeralTall = kit.TextSize("0", "marauth.kit.numeral")
            draw.SimpleText(self.spacedCaption, "marauth.kit.meta", width - ScreenScale(0.5), height - numeralTall + slide, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
        end

        numeralWide = numeralWide + ScreenScale(6)
    end

    local maxWide = width - numeralWide
    local y = height - ScreenScale(1) + slide

    draw.SimpleText(kit.Ellipsize(self.title, "marauth.kit.display", maxWide), "marauth.kit.display", 0, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

    if ( !self.spacedEyebrow ) then return end

    local _, titleTall = kit.TextSize("A", "marauth.kit.display")
    draw.SimpleText(kit.Ellipsize(self.spacedEyebrow, "marauth.kit.meta", maxWide), "marauth.kit.meta", 0, y - titleTall, self.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
end

vgui.Register("marauth.progression.header", HEADER, "Panel")

--- Docks a detail heading. See `marauth.progression.header`.
---@realm client
---@param parent Panel
---@param title string
---@param eyebrow? string
---@param numeral? string|number
---@param caption? string
---@param accent? Color
---@return Panel header
function ui.Heading(parent, title, eyebrow, numeral, caption, accent)
    local header = parent:Add("marauth.progression.header")
    header:Dock(TOP)
    header:DockMargin(0, ScreenScale(2), 0, ScreenScale(4))
    header:SetInfo(title, eyebrow, numeral, caption, accent)
    kit.Stamp(parent, header)

    return header
end

--- Docks a career rung. See `marauth.progression.rung`.
---@realm client
---@param parent Panel
---@param primary string
---@param requirements table
---@param accent? Color
---@return Panel rung
function ui.Rung(parent, primary, requirements, accent)
    local rung = parent:Add("marauth.progression.rung")
    rung:Dock(TOP)
    rung:SetRung(primary, requirements, accent)
    kit.Stamp(parent, rung)

    return rung
end

---@class marauth.progression.page : EditablePanel
--- One sub-page of the Progression tab: a view definition's entries listed in sections beside the open entry's detail, folding to a drill-down on narrow panes. A view definition is `{ id, title, order?, emptyTitle?, emptyBody?, pickTitle?, pickBody?, IsAvailable?(view), GetGroups(view, character), GetDefault?(view, character), BuildDetail(view, detail, character, entryID, page) }`, where `GetGroups` returns `{ { title, trailing?, entries = { { id, primary, secondary?, meta?, fraction?, lineColor?, accent?, icon?, tag? = { text, accent? } } } } }`. It refreshes in place, so a level gained with the tab open neither loses the list's scroll nor tears down the open detail.
local PAGE = {}

--- Binds the page to its tab and view definition and builds it.
---@realm client
---@param tab Panel The `marauth.tab.progression` panel.
---@param view table
function PAGE:Setup(tab, view)
    self.tab = tab
    self.view = view
    self.rows = {}
    self.order = {}
    self.listed = {}
    self.bOpen = false
    self.selectedID = marauth.kit.memory["progression." .. view.id]

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetEmptyText(marauth.language:Translate(view.pickTitle or "@progression.pick.title"), marauth.language:Translate(view.pickBody or "@progression.pick.body"))

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self.empty = self:Add("marauth.kit.page")
    self.empty:Dock(FILL)
    self.empty:SetVisible(false)

    self:Populate(false)
end

--- Rebuilds the list and, in place, the open detail. An entry that left the list closes; on a wide pane the default one opens in its place.
---@realm client
---@param bInPlace boolean Keep scroll offsets and skip the reveal, for a live refresh.
function PAGE:Populate(bInPlace)
    local character = ui.GetCharacter()
    local groups = istable(character) and self.view:GetGroups(character) or {}

    local count = 0
    for i = 1, #groups do
        count = count + #groups[i].entries
    end

    if ( count == 0 ) then
        self:ShowEmpty(istable(character))
        return
    end

    self:HideEmpty()
    self:PopulateList(groups, bInPlace)

    if ( !self.selectedID or !self.bOpen ) then return end

    if ( !self.listed[self.selectedID] ) then
        self:OnSelectedGone()
    elseif ( bInPlace ) then
        self.split:RefreshDetail()
    end
end

--- Swaps the split for the page's empty state.
---@realm client
---@param bHasCharacter boolean
function PAGE:ShowEmpty(bHasCharacter)
    self.rows = {}
    self.order = {}
    self.listed = {}
    self.bOpen = false

    self.split:SetVisible(false)
    self.empty:SetVisible(true)
    self.empty:Reset()

    if ( !bHasCharacter ) then
        self.empty:Empty(marauth.language:Get("progression.nocharacter.title"), marauth.language:Get("progression.nocharacter.body"))
        return
    end

    self.empty:Empty(marauth.language:Translate(self.view.emptyTitle or "@progression.empty.title"), marauth.language:Translate(self.view.emptyBody))
end

--- Brings the split back once the page has entries again.
---@realm client
function PAGE:HideEmpty()
    if ( self.split:IsVisible() and !self.empty:IsVisible() ) then return end

    self.empty:SetVisible(false)
    self.split:SetVisible(true)
    self.split:ClearDetail()
    self.bOpen = false
    self:InvalidateLayout()
end

--- The key a row's fill is remembered under.
---@realm client
---@param entryID string
---@return string
function PAGE:GetFractionKey(entryID)
    return self.view.id .. ".row." .. entryID
end

--- Rebuilds the list's sections and rows.
---@realm client
---@param groups table
---@param bInPlace boolean
function PAGE:PopulateList(groups, bInPlace)
    local list = self.split:GetList()
    local shown = {}

    for id, row in pairs(self.rows) do
        if ( IsValid(row) ) then
            shown[id] = row:GetShownFraction()
        end
    end

    list:Reset(bInPlace)
    self.rows = {}
    self.order = {}
    self.listed = {}

    for i = 1, #groups do
        local group = groups[i]
        if ( #group.entries == 0 ) then continue end

        list:Section(group.title, { trailing = group.trailing })

        for j = 1, #group.entries do
            self:AddRow(list, group.entries[j], shown[group.entries[j].id])
        end
    end
end

--- Adds one entry's row to the list.
---@realm client
---@param list Panel
---@param entry table
---@param shownFraction? number The fill the previous row had eased to.
function PAGE:AddRow(list, entry, shownFraction)
    local key = self:GetFractionKey(entry.id)

    local row = list:Add("marauth.progression.entry")
    row:Dock(TOP)
    row:SetEntry(entry, shownFraction or ui.fractionMemory[key] or 0)
    row:SetSelected(self.bOpen and entry.id == self.selectedID)
    row:SetClickable(true)
    row:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
    row.entryID = entry.id

    row.DoClick = function(this)
        self:OpenEntry(this.entryID)
    end

    kit.Stamp(list, row)

    ui.fractionMemory[key] = entry.fraction

    self.rows[entry.id] = row
    self.order[#self.order + 1] = entry.id
    self.listed[entry.id] = true
end

--- Opens an entry's detail and marks its row. Opening the entry that is already open does nothing.
---@realm client
---@param entryID string
function PAGE:OpenEntry(entryID)
    if ( !self.listed[entryID] ) then return end
    if ( self.bOpen and self.selectedID == entryID ) then return end

    self.selectedID = entryID
    self.bOpen = true
    marauth.kit.memory["progression." .. self.view.id] = entryID

    for id, row in pairs(self.rows) do
        row:SetSelected(id == entryID)
    end

    self.split:ShowDetail(function(detail)
        self:BuildDetail(detail, entryID)
    end)
end

--- Builds an entry's detail through the view, or an empty state once the character is gone.
---@realm client
---@param detail Panel A `marauth.kit.page`.
---@param entryID string
function PAGE:BuildDetail(detail, entryID)
    local character = ui.GetCharacter()
    if ( !istable(character) ) then
        detail:Empty(marauth.language:Get("progression.nocharacter.title"), marauth.language:Get("progression.nocharacter.body"))
        return
    end

    self.view:BuildDetail(detail, character, entryID, self)
end

--- Opens the entry the view prefers, else the one opened last, else the first listed.
---@realm client
function PAGE:OpenDefault()
    local id = self.selectedID

    if ( !self.listed[id] and isfunction(self.view.GetDefault) ) then
        local character = ui.GetCharacter()
        id = istable(character) and self.view:GetDefault(character) or nil
    end

    if ( !self.listed[id] ) then
        id = self.order[1]
    end

    if ( !id ) then return end

    self:OpenEntry(id)
end

--- Called when the open entry is no longer listed: a narrow pane slides back to the list, a wide one opens the default entry.
---@realm client
function PAGE:OnSelectedGone()
    self.selectedID = nil
    self.bOpen = false

    if ( self.split:IsCompact() ) then
        self.split:CloseDetail()
        return
    end

    self.split:ClearDetail()
    self:OpenDefault()
end

--- Called when the narrow pane's back link closes the detail.
---@realm client
function PAGE:OnDetailClosed()
    self.bOpen = false

    for _, row in pairs(self.rows) do
        row:SetSelected(false)
    end
end

function PAGE:PerformLayout(width, height)
    if ( self.bOpen or #self.order == 0 or kit.IsCompact(width) ) then return end

    self:OpenDefault()
end

vgui.Register("marauth.progression.page", PAGE, "EditablePanel")
