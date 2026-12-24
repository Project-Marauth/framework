--- The Settings tab of the F1 menu, built on the menu kit: a sub-page per option category, each a column of rows that name a setting, explain it and carry its control on the right. Only options registered with a `data.category` appear, and an option carrying a `data.privilege` appears only to players who hold it. Booleans get a switch, `data.choices` get a segmented strip or a dropdown, `data.bKeybind` numbers get a key button, and other numbers get a slider. Typing in the search field at the end of the strip gathers every match from every category onto one page.
---@realm client

local kit = marauth.kit

--- Shell memory key the tab remembers its last category page under.
local MEMORY_KEY = "settings"

--- Page id of the search results. Category pages are prefixed, so no category name can collide with it.
local SEARCH_PAGE = "search"

--- Prefix that turns a category name into its page id.
local CATEGORY_PREFIX = "category:"

--- Share of a row's width its control may take; a segmented strip wider than this folds into a dropdown.
local CONTROL_SHARE = 0.45

--- Width, in `ScreenScale` units, of a slider when its row has room for it.
local SLIDER_UNITS = 84

--- Phrase key of the tooltip guidance on a key button at rest.
local HINT_KEYBIND = "settings.hint.keybind"

--- Phrase key of the tooltip guidance on a key button while it listens.
local HINT_LISTENING = "settings.hint.listening"

--- Phrase key of the tooltip guidance on a slider.
local HINT_SLIDER = "settings.hint.slider"

--- Phrase key of the tooltip guidance on the search field.
local HINT_SEARCH = "settings.hint.search"

--- Session memory for the tab, which the menu builds afresh every time it opens: the search text as it was typed, and how far each page was scrolled, keyed by page id.
marauth.option.settingsMemory = marauth.option.settingsMemory or { query = "", scroll = {} }

hook.Add("CreateTabButtons", "marauth.tab.buttons.settings", function(buttons)
    buttons[#buttons + 1] = {
        title = marauth.language:Get("settings.title"),
        description = marauth.language:Get("settings.description"),
        icon = MARAUTH_MATERIAL_ICON_SETTINGS,
        glyph = "settings",
        panel = "marauth.tab.settings",
        bBottom = true,
    }
end)

--- Derives a readable label from an option id when the registration gave no `data.name`: the last dot segment, split at underscores, dashes and camelCase humps, each word capitalised.
---@realm client
---@param optionID string
---@return string label
local function prettifyOptionLabel(optionID)
    local label = string.match(optionID, "([^%.]+)$") or optionID
    label = string.gsub(label, "[_%-]", " ")
    label = string.gsub(label, "(%l)(%u)", "%1 %2")
    label = string.gsub(label, "(%a)([%w]*)", function(first, rest)
        return string.upper(first) .. rest
    end)

    return label
end

--- Builds the key a display string sorts by: case-insensitive, ignoring leading punctuation so decorated labels still land under their first letter, with digit runs zero-padded so "Slot 2" comes before "Slot 10".
---@realm client
---@param text string
---@return string key
local function buildSortKey(text)
    local key = string.lower(tostring(text or ""))
    key = string.gsub(key, "^[^%w]+", "")
    key = string.gsub(key, "%d+", function(digits)
        return string.rep("0", math.max(0, 12 - #digits)) .. digits
    end)

    return key
end

--- Which control an option gets, or nil when it has none in the tab, such as a table-typed option or a string without choices.
---@realm client
---@param stored table The option definition from `marauth.option.stored`.
---@return string|nil kind "keybind", "choice", "toggle" or "slider".
local function resolveControlKind(stored)
    local data = istable(stored.data) and stored.data or {}

    if ( data.bKeybind and stored.type == "number" ) then return "keybind" end
    if ( istable(data.choices) ) then return "choice" end
    if ( stored.type == "boolean" ) then return "toggle" end
    if ( stored.type == "number" ) then return "slider" end

    return nil
end

--- Turns an option's `data.choices` into kit entries. A choice may be a `{ value = v, label = "..." }` table or a bare value that is its own label.
---@realm client
---@param choices table
---@return table entries Array of `{ id, name }`.
local function buildChoices(choices)
    local entries = {}

    for i = 1, #choices do
        local choice = choices[i]

        if ( istable(choice) ) then
            local label = choice.label != nil and choice.label or choice.value
            entries[#entries + 1] = { id = choice.value, name = tostring(marauth.language:Translate(label)) }
        else
            entries[#entries + 1] = { id = choice, name = tostring(marauth.language:Translate(choice)) }
        end
    end

    return entries
end

--- Describes an option the way the tab lists it, or returns nil when the tab should not show it to the local player.
---@realm client
---@param optionID string
---@param stored table
---@return table|nil entry
local function describeOption(optionID, stored)
    local data = istable(stored.data) and stored.data or {}
    local category = data.category
    if ( !isstring(category) or category == "" ) then return nil end

    local categoryKey = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, category)
    category = marauth.language:Translate(category)

    local kind = resolveControlKind(stored)
    if ( !kind ) then return nil end

    if ( isstring(data.privilege) and IsValid(marauth.client) and !marauth.client:HasPrivilege(data.privilege) ) then return nil end

    local label = isstring(data.name) and marauth.language:Translate(data.name) or prettifyOptionLabel(optionID)
    local description = isstring(data.description) and string.Trim(marauth.language:Translate(data.description)) or ""

    return {
        id = optionID,
        stored = stored,
        data = data,
        kind = kind,
        category = category,
        categoryKey = categoryKey,
        label = label,
        description = description != "" and description or nil,
        key = buildSortKey(label),
        haystack = string.lower(table.concat({ optionID, label, category, description }, " ")),
    }
end

--- Orders two entries by display name, then by id.
---@realm client
---@param a table
---@param b table
---@return boolean
local function compareEntries(a, b)
    if ( a.key != b.key ) then return a.key < b.key end

    return a.id < b.id
end

--- Orders two categories by name.
---@realm client
---@param a table
---@param b table
---@return boolean
local function compareCategories(a, b)
    if ( a.key != b.key ) then return a.key < b.key end

    return a.name < b.name
end

--- Gathers every option the local player can see into categories, sorted the way the tab lists them: categories by name, and the options in each by display name.
---@realm client
---@return table categories Array of `{ name, key, options }`.
---@return number total How many options are listed across all of them.
local function collectCategories()
    local categories = {}
    local lookup = {}
    local total = 0

    for optionID, stored in pairs(marauth.option.stored) do
        local entry = describeOption(optionID, stored)
        if ( !entry ) then continue end

        local category = lookup[entry.categoryKey]
        if ( !category ) then
            category = { name = entry.category, key = buildSortKey(entry.category), options = {} }
            lookup[entry.categoryKey] = category
            categories[#categories + 1] = category
        end

        category.options[#category.options + 1] = entry
        total = total + 1
    end

    table.sort(categories, compareCategories)

    for i = 1, #categories do
        table.sort(categories[i].options, compareEntries)
    end

    return categories, total
end

--- Whether an entry contains every search word, each matched literally.
---@realm client
---@param entry table
---@param terms table
---@return boolean
local function matchesTerms(entry, terms)
    for i = 1, #terms do
        if ( !string.find(entry.haystack, terms[i], 1, true) ) then return false end
    end

    return true
end

--- A count of settings in words.
---@realm client
---@param count number
---@return string
local function describeCount(count)
    return marauth.language:GetPlural("settings.count", count)
end

--- An option's current value, falling back to its default.
---@realm client
---@param entry table
---@return any value
local function readOption(entry)
    return marauth.option:Get(entry.id, entry.stored.default)
end

---@class marauth.option.page : EditablePanel
--- One page of the Settings tab: a kit page with a row per option, grouped under category headers on the search page. While it is open it keeps every control in step with its option, so a change made anywhere else shows at once; it sizes the controls to the width it has, folding a segmented strip into a dropdown when it will not fit; and it remembers how far it was scrolled.
local PAGE = {}

--- Builds the page. `results` carries `{ count, total }` on the search page, where every group gets its own header.
---@realm client
---@param pageID string
---@param groups table Array of `{ name, options }`.
---@param results? table
function PAGE:Setup(pageID, groups, results)
    self.pageID = pageID
    self.memory = marauth.option.settingsMemory
    self.bindings = {}
    self.pendingScroll = tonumber(self.memory.scroll[pageID]) or 0

    self.scroll = self:Add("marauth.kit.page")
    self.scroll:Dock(FILL)

    if ( groups[1] == nil ) then
        self.scroll:Empty(marauth.language:Get("settings.search.empty.title"), marauth.language:Get("settings.search.empty.body"))
        return
    end

    if ( results ) then
        self.scroll:Body(marauth.language:Get("settings.search.showing", results.count, describeCount(results.total)), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    end

    for i = 1, #groups do
        local group = groups[i]
        local header = { trailing = describeCount(#group.options) }

        if ( !results ) then
            header.index = false
        end

        self.scroll:Section(group.name, header)

        for j = 1, #group.options do
            self:AddOption(group.options[j])
        end
    end
end

--- Docks one option's row and binds its control.
---@realm client
---@param entry table
function PAGE:AddOption(entry)
    local row = kit.Row(self.scroll, entry.label, entry.description)

    if ( entry.description ) then
        kit.Tip(row, entry.label, entry.description)
    end

    local binding = { entry = entry, row = row }

    if ( entry.kind == "toggle" ) then
        self:BindToggle(binding)
    elseif ( entry.kind == "slider" ) then
        self:BindSlider(binding)
    elseif ( entry.kind == "keybind" ) then
        self:BindKeybind(binding)
    else
        self:BindChoice(binding)
    end

    self.bindings[#self.bindings + 1] = binding
end

--- Gives a boolean option a switch. The whole row flips it.
---@realm client
---@param binding table
function PAGE:BindToggle(binding)
    local entry = binding.entry

    local toggle = vgui.Create("marauth.kit.toggle")
    toggle:SetValue(tobool(readOption(entry)), true)

    toggle.OnValueChanged = function(_, bValue)
        marauth.option:Set(entry.id, bValue)
    end

    if ( entry.description ) then
        kit.Tip(toggle, entry.label, entry.description)
    end

    binding.row:AddTrailing(toggle)
    binding.row:SetClickable(true)

    binding.row.DoClick = function()
        toggle:DoClick()
    end

    binding.control = toggle
end

--- Gives a number option a slider, bounded by `min` and `max` (0 and 1 unless given), snapping to `step` and showing `decimals` places: two, or none for a whole-number step, unless given.
---@realm client
---@param binding table
function PAGE:BindSlider(binding)
    local entry = binding.entry
    local data = entry.data
    local step = tonumber(data.step)
    local defaultDecimals = ( step and step > 0 and step % 1 == 0 ) and 0 or 2

    local slider = vgui.Create("marauth.kit.slider")
    slider:SetRange(tonumber(data.min) or 0, tonumber(data.max) or 1, step, tonumber(data.decimals) or defaultDecimals)
    slider:SetValue(readOption(entry), true)

    slider.OnValueChanged = function(_, value)
        marauth.option:Set(entry.id, value)
    end

    kit.Tip(slider, entry.label, marauth.language:Get(HINT_SLIDER))

    binding.row:AddTrailing(slider)
    binding.control = slider
end

--- Gives a `bKeybind` option a key button, whose right-click restores the registered default.
---@realm client
---@param binding table
function PAGE:BindKeybind(binding)
    local entry = binding.entry

    local keybind = vgui.Create("marauth.kit.keybind")
    keybind:SetDefault(tonumber(entry.stored.default) or 0)
    keybind:SetValue(tonumber(readOption(entry)) or 0, true)

    keybind.OnValueChanged = function(_, code)
        marauth.option:Set(entry.id, code)
    end

    keybind.OnCaptureChanged = function(this, bCapturing)
        kit.Tip(this, entry.label, marauth.language:Get(bCapturing and HINT_LISTENING or HINT_KEYBIND))
    end

    kit.Tip(keybind, entry.label, marauth.language:Get(HINT_KEYBIND))

    binding.row:AddTrailing(keybind)
    binding.control = keybind
end

--- Gives an option with `data.choices` both a segmented strip and a dropdown; `FitBinding` shows the strip while it fits and the dropdown otherwise.
---@realm client
---@param binding table
function PAGE:BindChoice(binding)
    local entry = binding.entry
    local choices = buildChoices(entry.data.choices)
    local value = readOption(entry)

    local dropdown = vgui.Create("marauth.kit.dropdown")
    dropdown:SetChoices(choices)
    dropdown:SetValue(value, true)

    dropdown.OnValueChanged = function(_, id)
        marauth.option:Set(entry.id, id)
    end

    local segments = vgui.Create("marauth.kit.segments")
    segments:SetChoices(choices)
    segments:SetValue(value, true)

    segments.OnValueChanged = function(_, id)
        marauth.option:Set(entry.id, id)
    end

    if ( entry.description ) then
        kit.Tip(dropdown, entry.label, entry.description)
    end

    binding.row:AddTrailing(dropdown)
    binding.row:AddTrailing(segments)
    binding.dropdown = dropdown
    binding.segments = segments
    binding.choiceCount = #choices
end

--- Brings one control in line with its option's current value, unless the player is busy with it.
---@realm client
---@param binding table
function PAGE:SyncBinding(binding)
    local entry = binding.entry
    local value = readOption(entry)
    local kind = entry.kind

    if ( kind == "toggle" ) then
        binding.control:SetValue(tobool(value), true)
    elseif ( kind == "slider" ) then
        if ( binding.control:IsDragging() ) then return end

        binding.control:SetValue(value, true)
    elseif ( kind == "keybind" ) then
        if ( binding.control:IsCapturing() ) then return end

        binding.control:SetValue(tonumber(value) or 0, true)
    else
        binding.segments:SetValue(value, true)
        binding.dropdown:SetValue(value, true)
    end
end

--- Sizes one control to the room its row leaves: sliders shrink to it, and the segmented strip gives way to the dropdown once it would take more, or when there are no choices to lay out.
---@realm client
---@param binding table
---@param budget number Widest a control may be, in pixels.
function PAGE:FitBinding(binding, budget)
    local kind = binding.entry.kind

    if ( kind == "slider" ) then
        binding.control:SetWide(math.min(ScreenScale(SLIDER_UNITS), budget))
    elseif ( kind == "choice" ) then
        local bChips = binding.choiceCount > 0 and binding.segments:GetContentWide() <= budget

        binding.segments:SetVisible(bChips)
        binding.dropdown:SetVisible(!bChips)
        binding.dropdown:SetWide(math.min(binding.dropdown:GetPreferredWide(), budget))
    end

    binding.row:InvalidateLayout()
end

function PAGE:PerformLayout(width)
    if ( !self.bindings ) then return end

    local budget = math.floor(math.max(0, width - ScreenScale(4)) * CONTROL_SHARE)
    if ( budget == self.layoutBudget ) then return end

    self.layoutBudget = budget

    for i = 1, #self.bindings do
        self:FitBinding(self.bindings[i], budget)
    end
end

--- Returns the page to where it was last left, once its size and content have held still for a frame, so a scroll offset is never applied to a list that is still laying out.
---@realm client
function PAGE:RestoreScroll()
    if ( self.bScrollRestored ) then return end

    local scroll = self.scroll
    if ( scroll:GetWide() <= 1 or scroll:GetTall() <= 1 ) then return end

    local key = scroll:GetWide() .. "x" .. scroll:GetTall() .. "x" .. scroll:GetCanvas():GetTall()
    if ( key != self.restoreKey ) then
        self.restoreKey = key
        return
    end

    if ( self.pendingScroll > 0 ) then
        scroll:JumpTo(self.pendingScroll)
    end

    self.bScrollRestored = true
end

function PAGE:Think()
    if ( !self.bindings ) then return end

    for i = 1, #self.bindings do
        self:SyncBinding(self.bindings[i])
    end

    self:RestoreScroll()

    if ( self.bScrollRestored ) then
        self.memory.scroll[self.pageID] = self.scroll:GetScrollY()
    end
end

vgui.Register("marauth.option.page", PAGE, "EditablePanel")

---@class marauth.tab.settings : EditablePanel
--- The tab itself: a kit shell with one sub-tab per category and the search field in the strip's trailing slot. While a search is typed the strip holds a single Results page; clearing it returns to the category the player last had open.
local PANEL = {}

function PANEL:Init()
    self.memory = marauth.option.settingsMemory
    self.query = ""
    self.terms = {}
    self.pageIDs = {}

    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)

    self:BuildSearch()

    self.categories, self.total = collectCategories()
    self:SetQuery(self.memory.query, true)
end

--- Builds the search field and its clear action in the strip's trailing slot, restoring the text from the last time the tab was open.
---@realm client
function PANEL:BuildSearch()
    local trailing = self.shell:GetTrailing()
    kit.KeepDockOrder(trailing)

    self.clear = trailing:Add("marauth.kit.inline")
    self.clear:Dock(RIGHT)
    self.clear:DockMargin(ScreenScale(2), ScreenScale(2.5), 0, ScreenScale(2.5))
    self.clear:SetAction(marauth.language:Get("settings.search.clear"))

    self.clear:SetCallback(function()
        self:ClearSearch()
    end)

    kit.Tip(self.clear, marauth.language:Get("settings.search.clear.tip"))

    self.search = kit.Search(trailing, marauth.language:Get("settings.search.placeholder"), function()
        self:SetQuery(self.search:GetValue())
    end)

    self.search:Dock(FILL)
    self.search:DockMargin(ScreenScale(4), ScreenScale(1.5), 0, ScreenScale(1.5))
    self.search:SetText(tostring(self.memory.query or ""))

    self.search.OnKeyCode = function(_, code)
        if ( code == KEY_ESCAPE ) then
            self:OnSearchEscape()
        end
    end

    kit.Tip(self.search, marauth.language:Get("settings.search"), marauth.language:Get(HINT_SEARCH))
end

--- Clears a search on Escape and closes the pause menu Escape opens with it, so clearing the field does not leave the player looking at the pause menu. An empty field leaves Escape to the pause menu.
---@realm client
function PANEL:OnSearchEscape()
    if ( self.search:GetText() == "" ) then return end

    self:ClearSearch()
    self.escapeUntil = RealTime() + 0.25
    self:WatchEscape()
end

--- Closes the pause menu if it opens within a moment of Escape clearing the search, since it can open a frame after the field hears the key.
---@realm client
function PANEL:WatchEscape()
    if ( !self.escapeUntil ) then return end

    if ( kit.TakeEscape() or RealTime() > self.escapeUntil ) then
        self.escapeUntil = nil
    end
end

function PANEL:Think()
    self:WatchEscape()
end

--- Empties the search and puts the cursor back in the field.
---@realm client
function PANEL:ClearSearch()
    self.search:SetText("")
    self:SetQuery("")
    self.search:RequestFocus()
end

--- Applies the search text: an empty one shows the category pages, anything else the Results page. Words match literally and without regard to case.
---@realm client
---@param text string The text as it was typed.
---@param bInitial? boolean Whether the tab is opening, which builds the pages without a transition.
function PANEL:SetQuery(text, bInitial)
    text = tostring(text or "")
    self.memory.query = text
    self.clear:SetVisible(text != "")
    self.shell:GetTrailing():InvalidateLayout()

    local normalized = string.lower(string.Trim(text))
    if ( !bInitial and normalized == self.query ) then return end

    local bWasSearching = self.query != ""
    self.query = normalized
    self.terms = {}

    for term in string.gmatch(normalized, "%S+") do
        self.terms[#self.terms + 1] = term
    end

    if ( !bInitial ) then
        self.memory.scroll[SEARCH_PAGE] = nil
    end

    self:ShowPages(bInitial == true, bWasSearching)
end

--- Puts the right pages in the shell for the current search, or the tab's empty state when there is nothing to list at all.
---@realm client
---@param bInitial boolean
---@param bWasSearching boolean
function PANEL:ShowPages(bInitial, bWasSearching)
    if ( self.total == 0 ) then
        self.shell:SetPages({})
        self.shell:ShowEmpty(marauth.language:Get("settings.empty.title"), marauth.language:Get("settings.empty.body"))
        return
    end

    if ( self.query == "" ) then
        self:ShowCategories(bInitial)
    else
        self:ShowResults(bInitial, bWasSearching)
    end
end

--- The shell's page definitions, one per category in the tab's order. Also records which page ids exist.
---@realm client
---@return table pages
function PANEL:GetCategoryPages()
    local pages = {}
    self.pageIDs = {}

    for i = 1, #self.categories do
        local category = self.categories[i]
        local id = CATEGORY_PREFIX .. category.name

        pages[i] = {
            id = id,
            title = category.name,
            order = i,
            build = function(container)
                self:BuildPage(container, id, { category })
            end,
        }

        self.pageIDs[id] = true
    end

    return pages
end

--- Shows the category pages, opening the one the player last had open.
---@realm client
---@param bInitial boolean
function PANEL:ShowCategories(bInitial)
    self.shell:SetMemoryKey(MEMORY_KEY)
    self.shell:SetPages(self:GetCategoryPages())

    if ( bInitial ) then
        self.shell:Open()
        return
    end

    local remembered = marauth.kit.memory[MEMORY_KEY]
    if ( !isstring(remembered) or !self.pageIDs[remembered] ) then
        remembered = CATEGORY_PREFIX .. self.categories[1].name
    end

    self.shell:SelectPage(remembered)
end

--- Every category's options that match the search, in the tab's order, skipping categories with none.
---@realm client
---@return table groups Array of `{ name, options }`.
---@return number count Matches across all groups.
function PANEL:GetMatches()
    local groups = {}
    local count = 0

    for i = 1, #self.categories do
        local category = self.categories[i]
        local options = {}

        for j = 1, #category.options do
            if ( matchesTerms(category.options[j], self.terms) ) then
                options[#options + 1] = category.options[j]
            end
        end

        if ( options[1] != nil ) then
            groups[#groups + 1] = { name = category.name, options = options }
            count = count + #options
        end
    end

    return groups, count
end

--- Shows the Results page for the current search, rebuilding it in place while the player keeps typing. The shell stops remembering pages meanwhile, so the category to return to stays remembered.
---@realm client
---@param bInitial boolean
---@param bWasSearching boolean
function PANEL:ShowResults(bInitial, bWasSearching)
    self.shell:SetMemoryKey(nil)
    self.matches, self.matchCount = self:GetMatches()

    local count = self.matchCount > 0 and self.matchCount or nil

    if ( bWasSearching and !bInitial ) then
        self.shell:SetPageCount(SEARCH_PAGE, count)
        self.shell:RefreshActive()
        return
    end

    self.shell:SetPages({
        {
            id = SEARCH_PAGE,
            title = marauth.language:Get("settings.search.results"),
            count = count,
            build = function(container)
                self:BuildPage(container, SEARCH_PAGE, self.matches, { count = self.matchCount, total = self.total })
            end,
        },
    })

    if ( bInitial ) then
        self.shell:Open(SEARCH_PAGE)
        return
    end

    self.shell:SelectPage(SEARCH_PAGE)
end

--- Builds a page into the container the shell made for it.
---@realm client
---@param container Panel
---@param pageID string
---@param groups table
---@param results? table
function PANEL:BuildPage(container, pageID, groups, results)
    local page = container:Add("marauth.option.page")
    page:Dock(FILL)
    page:Setup(pageID, groups, results)
end

function PANEL:PerformLayout(width)
    local column = math.min(width, ScreenScale(MARAUTH_KIT_COLUMN_WIDTH))
    local wide = math.floor(math.Clamp(column * 0.3, ScreenScale(64), ScreenScale(110)))
    if ( wide == self.trailingWide ) then return end

    self.trailingWide = wide
    self.shell:SetTrailingWide(wide)
end

vgui.Register("marauth.tab.settings", PANEL, "EditablePanel")
