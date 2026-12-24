--- The filter toolbar over the Logs feed, after the platform's: a search across everything and a search by player, the event type and the period, the category toggles, and the filters in force as chips that each remove themselves. Typing settles for a moment before it applies, so the feed is not asked again on every key.
---@realm client

local logs = marauth.admin.logs
local kit = marauth.kit

--- Seconds of quiet after typing before a search applies.
local TYPING_SETTLE = 0.45

--- Width, in `ScreenScale` units, below which paired controls stack.
local PAIR_STACK_UNITS = 230

--- Period choices: id, chip label, and the phrase a filter chip uses.
local PERIODS = {
    { id = 0,   name = "admin.panel.logs.period.any" },
    { id = 1,   name = "admin.panel.logs.period.hour.name",  phrase = "admin.panel.logs.period.hour.phrase" },
    { id = 24,  name = "admin.panel.logs.period.day.name",   phrase = "admin.panel.logs.period.day.phrase" },
    { id = 168, name = "admin.panel.logs.period.week.name",     phrase = "admin.panel.logs.period.week.phrase" },
    { id = 720, name = "admin.panel.logs.period.month.name",    phrase = "admin.panel.logs.period.month.phrase" },
}

--- The height a panel's docked children need, margins included.
---@realm client
---@param panel Panel
---@return number tall
local function contentTall(panel)
    local tall = 0
    local _, padTop, _, padBottom = panel:GetDockPadding()

    for _, child in ipairs(panel:GetChildren()) do
        if ( !child:IsVisible() ) then continue end

        local _, top, _, bottom = child:GetDockMargin()
        tall = tall + child:GetTall() + top + bottom
    end

    return tall + padTop + padBottom
end

--- Keeps a stack of docked children's container as tall as its content, telling its parent when that changes.
---@realm client
---@param panel Panel
local function fitHeight(panel)
    local tall = math.ceil(contentTall(panel))
    if ( tall == panel:GetTall() ) then return end

    panel:SetTall(tall)
    panel:InvalidateParent()
end

---@class marauth.admin.logs.column : EditablePanel
--- One labelled control: a caption over whatever is docked beneath it, as tall as its content.
local COLUMN = {}

function COLUMN:Init()
    kit.KeepDockOrder(self)
end

COLUMN.Think = fitHeight

vgui.Register("marauth.admin.logs.column", COLUMN, "EditablePanel")

---@class marauth.admin.logs.pair : EditablePanel
--- Two columns side by side, stacking when the page is too narrow for both.
local PAIR = {}

function PAIR:Init()
    self.split = 0.5
    self.left = self:Add("marauth.admin.logs.column")
    self.right = self:Add("marauth.admin.logs.column")
end

--- Sets the left column's share of the width.
---@realm client
---@param split number
function PAIR:SetSplit(split)
    self.split = split
    self:InvalidateLayout()
end

--- The height both columns need at a width.
---@realm client
---@param width number
---@return number tall
function PAIR:GetNeededTall(width)
    if ( width < ScreenScale(PAIR_STACK_UNITS) ) then
        return self.left:GetTall() + ScreenScale(1) + self.right:GetTall()
    end

    return math.max(self.left:GetTall(), self.right:GetTall())
end

function PAIR:PerformLayout(width)
    local gap = ScreenScale(8)

    if ( width < ScreenScale(PAIR_STACK_UNITS) ) then
        self.left:SetWide(width)
        self.right:SetWide(width)
        self.left:SetPos(0, 0)
        self.right:SetPos(0, self.left:GetTall() + ScreenScale(1))
    else
        local leftWide = math.floor(( width - gap ) * self.split)

        self.left:SetWide(leftWide)
        self.right:SetWide(width - gap - leftWide)
        self.left:SetPos(0, 0)
        self.right:SetPos(leftWide + gap, 0)
    end
end

function PAIR:Think()
    kit.ApplyReveal(self)

    local tall = math.ceil(self:GetNeededTall(self:GetWide()))
    if ( tall == self:GetTall() ) then return end

    self:SetTall(tall)
    self:InvalidateLayout()
    self:InvalidateParent()
end

vgui.Register("marauth.admin.logs.pair", PAIR, "EditablePanel")

---@class marauth.admin.logs.chip : marauth.button.base
--- A filter in force: its description in a hairline box with a cross, inverting on hover; clicking it removes the filter.
local CHIP = {}

function CHIP:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(9))
end

--- Binds the description and sizes the chip to fit it.
---@realm client
---@param text string
function CHIP:SetLabel(text)
    self.label = text
    self:SetWide(kit.TextSize(text, "marauth.kit.small") + ScreenScale(12))
end

function CHIP:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)

    if ( isfunction(self.OnRemoveFilter) ) then
        self:OnRemoveFilter()
    end
end

function CHIP:OnCursorEntered()
    kit.PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER, 0.5)
end

function CHIP:OnCursorExited()
end

function CHIP:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())

    if ( frac > 0.01 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 225 * frac))
    end

    kit.Frame(width, height, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 70, 255)))

    local color = frac > 0.5 and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE_80
    draw.SimpleText(self.label or "", "marauth.kit.small", ScreenScale(3), height / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local size = ScreenScale(1.4)
    local cx = width - ScreenScale(4)
    local cy = height / 2

    surface.SetDrawColor(color)
    surface.DrawLine(cx - size, cy - size, cx + size, cy + size)
    surface.DrawLine(cx - size, cy + size, cx + size, cy - size)
end

function CHIP:PaintOver()
end

vgui.Register("marauth.admin.logs.chip", CHIP, "marauth.button.base")

---@class marauth.admin.logs.toolbar : EditablePanel
--- The filter toolbar. `SetFilter` binds what is in force; a change the staff member makes calls `OnFilterChanged(filter)` with a fresh, normalized filter.
local TOOLBAR = {}

function TOOLBAR:Init()
    kit.KeepDockOrder(self)

    self.filter = {}
    self.typing = {}

    local search = self:Add("marauth.admin.logs.pair")
    search:Dock(TOP)
    search:SetSplit(0.6)

    self.searchEntry = self:AddEntry(search.left, marauth.language:Get("admin.panel.logs.search.title"), marauth.language:Get("admin.panel.logs.search.placeholder"), "q", marauth.language:Get("admin.panel.logs.search.hint", MARAUTH_CONFIG_LOGS_SEARCH_DAYS))
    self.playerEntry = self:AddEntry(search.right, marauth.language:Get("admin.panel.logs.player.title"), marauth.language:Get("admin.panel.logs.player.placeholder"), "player", marauth.language:Get("admin.panel.logs.player.hint"))

    local picks = self:Add("marauth.admin.logs.pair")
    picks:Dock(TOP)
    picks:DockMargin(0, ScreenScale(1), 0, 0)
    picks:SetSplit(0.4)

    kit.Caption(picks.left, marauth.language:Get("admin.panel.logs.filter.type"))

    self.typeButton = kit.Action(picks.left, marauth.language:Get("admin.panel.logs.type.all"), function()
        self:OpenTypePicker()
    end, { tip = marauth.language:Get("admin.panel.logs.filter.type"), tipBody = marauth.language:Get("admin.panel.logs.filter.type.body") })

    self.typeButton:Dock(TOP)
    self.typeButton:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))

    kit.Caption(picks.right, marauth.language:Get("admin.panel.logs.filter.period"))
    self:BuildPeriods(picks.right)

    local categories = self:Add("marauth.admin.logs.column")
    categories:Dock(TOP)
    categories:DockMargin(0, ScreenScale(1), 0, 0)
    kit.Caption(categories, marauth.language:Get("admin.panel.logs.filter.categories"))
    self:BuildCategories(categories)

    self.active = self:Add("DIconLayout")
    self.active:Dock(TOP)
    self.active:DockMargin(0, 0, 0, ScreenScale(3))
    self.active:SetSpaceX(ScreenScale(2))
    self.active:SetSpaceY(ScreenScale(2))
    self.active:SetVisible(false)
end

function TOOLBAR:Think()
    self:ApplySettledTyping()
    fitHeight(self)
end

--- Adds a labelled text field to a column; typing in it settles, then applies to `key` in the filter.
---@realm client
---@param column Panel
---@param caption string
---@param placeholder string
---@param key string Filter key the field edits.
---@param hint string
---@return Panel entry
function TOOLBAR:AddEntry(column, caption, placeholder, key, hint)
    kit.Caption(column, caption)

    local entry = column:Add("DTextEntry")
    entry:Dock(TOP)
    entry:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    entry:SetTall(ScreenScale(11))
    kit.StyleEntry(entry, placeholder)
    kit.Tip(entry, caption, hint)

    entry.OnChange = function()
        self.typing[key] = RealTime()
    end

    entry.OnEnter = function(this)
        self.typing[key] = nil
        self:SetField(key, this:GetValue())
    end

    entry.logsKey = key

    return entry
end

--- Applies a field whose typing has settled.
---@realm client
function TOOLBAR:ApplySettledTyping()
    for key, typedAt in pairs(self.typing) do
        if ( RealTime() - typedAt < TYPING_SETTLE ) then continue end

        self.typing[key] = nil

        local entry = key == "q" and self.searchEntry or self.playerEntry
        self:SetField(key, entry:GetValue())
    end
end

--- Builds the period chips, with one more that only shows while a bar's period is picked.
---@realm client
---@param column Panel
function TOOLBAR:BuildPeriods(column)
    local row = column:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))

    for i = 1, #PERIODS do
        local period = PERIODS[i]

        local chip = row:Add("marauth.kit.choice")
        chip:SetChoice(marauth.language:Get(period.name))

        chip.Think = function(this)
            this:SetSelected(!self.filter.from and !self.filter.to and ( self.filter.hours or 0 ) == period.id)
        end

        chip.DoClick = function()
            self:SetPeriod(period.id)
        end
    end

    local picked = row:Add("marauth.kit.choice")
    picked:SetChoice(marauth.language:Get("admin.panel.logs.period.picked"), MARAUTH_COLOR_INFO)
    picked:SetSelected(true)
    picked:SetVisible(false)
    kit.Tip(picked, marauth.language:Get("admin.panel.logs.period.picked"), marauth.language:Get("admin.panel.logs.period.picked.body"))

    self.pickedChip = picked
    self.periodRow = row
end

--- Builds the category toggles. Any number may be on; none on means every category.
---@realm client
---@param column Panel
function TOOLBAR:BuildCategories(column)
    local row = column:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))

    for i = 1, #logs.categories do
        local category = logs.categories[i]

        local chip = row:Add("marauth.kit.choice")
        chip:SetChoice(marauth.language:Translate(category.name))

        chip.Think = function(this)
            this:SetSelected(istable(self.filter.categories) and self.filter.categories[category.id] == true)
        end

        chip.DoClick = function()
            self:ToggleCategory(category.id)
        end

        kit.Tip(chip, marauth.language:Translate(category.name), marauth.language:Translate(category.description))
    end
end

--- Binds the filter in force, and the name of the person it is narrowed to when it is.
---@realm client
---@param filter table A normalized filter.
---@param personName? string
function TOOLBAR:SetFilter(filter, personName)
    self.filter = table.Copy(filter)
    self.personName = personName

    if ( !self.searchEntry:HasFocus() and self.searchEntry:GetValue() != ( filter.q or "" ) ) then
        self.searchEntry:SetValue(filter.q or "")
    end

    if ( !self.playerEntry:HasFocus() and self.playerEntry:GetValue() != ( filter.player or "" ) ) then
        self.playerEntry:SetValue(filter.player or "")
    end

    local bRange = filter.from != nil or filter.to != nil
    if ( self.pickedChip:IsVisible() != bRange ) then
        self.pickedChip:SetVisible(bRange)
        self.periodRow:InvalidateLayout()
    end

    local def = filter.type and logs.types[filter.type]
    self.typeButton:SetWide(0)
    self.typeButton:SetAction(def and marauth.language:Translate(def.label) or marauth.language:Get("admin.panel.logs.type.all"), def and MARAUTH_COLOR_INFO or nil)

    self:BuildActiveChips()
end

--- Hands a changed filter on, normalized.
---@realm client
---@param filter table
function TOOLBAR:Commit(filter)
    filter = logs:NormalizeFilter(filter)
    self:SetFilter(filter, filter.person and self.personName or nil)

    if ( isfunction(self.OnFilterChanged) ) then
        self:OnFilterChanged(filter)
    end
end

--- Called with each filter the staff member makes. Override it.
---@realm client
---@param filter table
function TOOLBAR:OnFilterChanged(filter)
end

--- Sets one text field of the filter.
---@realm client
---@param key string
---@param value string
function TOOLBAR:SetField(key, value)
    local filter = table.Copy(self.filter)
    value = string.Trim(value or "")
    filter[key] = value != "" and value or nil

    if ( filter[key] == self.filter[key] ) then return end

    self:Commit(filter)
end

--- Picks a period in hours, or any time for 0, leaving a picked bar behind.
---@realm client
---@param hours number
function TOOLBAR:SetPeriod(hours)
    local filter = table.Copy(self.filter)
    filter.hours = hours > 0 and hours or nil
    filter.from = nil
    filter.to = nil

    self:Commit(filter)
end

--- Turns one category on or off.
---@realm client
---@param id string
function TOOLBAR:ToggleCategory(id)
    local filter = table.Copy(self.filter)
    local categories = istable(filter.categories) and filter.categories or {}

    categories[id] = !categories[id] or nil
    filter.categories = next(categories) and categories or nil

    self:Commit(filter)
end

--- Removes some keys from the filter.
---@realm client
---@param ... string Keys to clear.
function TOOLBAR:Clear(...)
    local filter = table.Copy(self.filter)

    for _, key in ipairs({...}) do
        filter[key] = nil
    end

    self:Commit(filter)
end

--- Describes the period in force for its chip.
---@realm client
---@return string|nil text
function TOOLBAR:DescribePeriod()
    local filter = self.filter

    if ( filter.from and filter.to ) then
        return marauth.language:Get("admin.panel.logs.period.range", os.date("%d %b %H:%M", filter.from), os.date("%H:%M", filter.to + 1))
    end

    if ( filter.from ) then
        return marauth.language:Get("admin.panel.logs.period.from", os.date("%d %b %H:%M", filter.from))
    end

    if ( filter.to ) then
        return marauth.language:Get("admin.panel.logs.period.until", os.date("%H:%M", filter.to + 1))
    end

    for i = 1, #PERIODS do
        if ( PERIODS[i].id == filter.hours and PERIODS[i].phrase ) then
            return marauth.language:Get("admin.panel.logs.chip.period", marauth.language:Get(PERIODS[i].phrase))
        end
    end
end

--- The chips for every filter in force, each with the keys it clears.
---@realm client
---@return table chips Array of `{ label, keys }`.
function TOOLBAR:GetActiveChips()
    local filter = self.filter
    local chips = {}

    if ( filter.person ) then
        chips[#chips + 1] = { label = marauth.language:Get("admin.panel.logs.chip.person", self.personName or filter.person), keys = { "person" } }
    end

    if ( filter.q ) then
        chips[#chips + 1] = { label = marauth.language:Get("admin.panel.logs.chip.search", filter.q), keys = { "q" } }
    end

    if ( filter.player ) then
        chips[#chips + 1] = { label = marauth.language:Get("admin.panel.logs.chip.player", filter.player), keys = { "player" } }
    end

    if ( filter.type ) then
        chips[#chips + 1] = { label = marauth.language:Get("admin.panel.logs.chip.event", marauth.language:Translate(logs:GetType(filter.type).label)), keys = { "type" } }
    end

    if ( istable(filter.categories) ) then
        local names = {}

        for i = 1, #logs.categories do
            if ( filter.categories[logs.categories[i].id] ) then
                names[#names + 1] = marauth.language:Translate(logs.categories[i].name)
            end
        end

        chips[#chips + 1] = { label = marauth.language:Get(#names == 1 and "admin.panel.logs.chip.category" or "admin.panel.logs.chip.categories", table.concat(names, ", ")), keys = { "categories" } }
    end

    local period = self:DescribePeriod()
    if ( period ) then
        chips[#chips + 1] = { label = period, keys = { "hours", "from", "to" } }
    end

    return chips
end

--- Rebuilds the row of filters in force, with a way to clear them all once there are two or more.
---@realm client
function TOOLBAR:BuildActiveChips()
    self.active:Clear()

    local chips = self:GetActiveChips()

    for i = 1, #chips do
        local def = chips[i]

        local chip = self.active:Add("marauth.admin.logs.chip")
        chip:SetLabel(def.label)

        chip.OnRemoveFilter = function()
            self:Clear(unpack(def.keys))
        end

        kit.Tip(chip, marauth.language:Get("admin.panel.logs.chip.remove"), def.label)
    end

    if ( #chips > 1 ) then
        local clear = self.active:Add("marauth.kit.inline")
        clear:SetAction(marauth.language:Get("admin.panel.logs.filter.clear"), MARAUTH_COLOR_INFO)
        clear:SetTall(ScreenScale(9))

        clear:SetCallback(function()
            self.personName = nil
            self:Commit({})
        end)
    end

    self.active:SetVisible(#chips > 0)
    self.active:InvalidateLayout()
end

--- Opens the event type picker: every registered type under its category, searchable, with the one in force marked.
---@realm client
function TOOLBAR:OpenTypePicker()
    local modal = kit.Modal(marauth.language:Get("admin.panel.logs.type.title"), ScreenScale(210), math.min(ScrH() * 0.8, ScreenScale(250)))

    local list

    local search = kit.Search(modal, marauth.language:Get("admin.panel.logs.type.search"), function(text)
        self:FillTypePicker(list, modal, string.lower(text or ""))
    end)

    list = modal:Add("marauth.kit.page")
    list:Dock(FILL)
    list:SetEdgePadding(0, ScreenScale(2))

    self:FillTypePicker(list, modal, "")
    search:RequestFocus()
end

--- Lists the event types matching a search in the picker.
---@realm client
---@param list Panel A `marauth.kit.page`.
---@param modal Panel The picker, closed once a type is picked.
---@param needle string Lowercased search text.
function TOOLBAR:FillTypePicker(list, modal, needle)
    list:Reset(true)

    if ( needle == "" ) then
        list:Row(marauth.language:Get("admin.panel.logs.type.all"), marauth.language:Get("admin.panel.logs.type.all.body"), {
            bSelected = self.filter.type == nil,
            onClick = function()
                modal:Close()
                self:Clear("type")
            end,
        })
    end

    local bAny = false

    for i = 1, #logs.categories do
        local category = logs.categories[i]
        local types = logs:GetTypesIn(category.id)
        local shown = {}

        for j = 1, #types do
            local def = types[j]
            if ( needle == "" or string.find(string.lower(marauth.language:Translate(def.label) .. " " .. def.id), needle, 1, true) ) then
                shown[#shown + 1] = def
            end
        end

        if ( #shown == 0 ) then continue end

        bAny = true
        list:Section(marauth.language:Translate(category.name), { index = false, trailing = tostring(#shown) })

        for j = 1, #shown do
            local def = shown[j]

            list:Row(marauth.language:Translate(def.label), nil, {
                meta = def.id,
                bSelected = self.filter.type == def.id,
                onClick = function()
                    modal:Close()

                    local filter = table.Copy(self.filter)
                    filter.type = def.id
                    self:Commit(filter)
                end,
            })
        end
    end

    if ( !bAny ) then
        list:Empty(marauth.language:Get("admin.panel.logs.type.nomatch.title"), marauth.language:Get("admin.panel.logs.type.nomatch.body"))
    end
end

vgui.Register("marauth.admin.logs.toolbar", TOOLBAR, "EditablePanel")
