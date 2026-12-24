--- The Voice Lines help page: a kit split that browses the voice catalogue by pack, then category, then phrase, with a search across the current scope, and a detail that previews a recording privately and drops its exact alias into the chat draft.
---@realm client

local kit = marauth.kit

--- Phrase rows shown before the list offers to show more.
local PAGE_SIZE = 50

--- Separator between the parts of a secondary line.
local SEPARATOR = "  \xC2\xB7  "

--- Splits a catalogue category such as "Canals / Arlene" into its group and its own name.
---@realm client
---@param category string
---@return string|nil group Nil when the category has no group.
---@return string name
local function SplitCategory(category)
    local group, name = string.match(category, "^(.-)%s*/%s*(.*)$")
    if ( !group or group == "" ) then
        return nil, marauth.voices:GetCategoryName(category)
    end

    if ( name == "" ) then
        name = marauth.language:Get("voices.category.general")
    end

    return group, name
end

--- Formats a duration in seconds.
---@realm client
---@param seconds number
---@return string
local function FormatSeconds(seconds)
    return marauth.language:Get("voices.browser.seconds", string.format("%.1f", tonumber(seconds) or 0))
end

---@class marauth.help.voices : EditablePanel
--- Voice catalogue browser. The list drills from voice packs into a pack's categories and then its phrases; typing a search lists matching phrases from the open pack, or from every pack at the top level. Picking a phrase opens its recordings in the detail.
local PANEL = {}

function PANEL:Init()
    self.query = ""
    self.resultPanels = {}
    self.rows = {}

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetListWidth(0.45, 120, 190)
    self.split:SetEmptyText(marauth.language:Get("voices.browser.empty.title"), marauth.language:Get("voices.browser.empty.body"))
    self.split:ClearDetail()

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self.list = self.split:GetList()
    self.search = kit.Search(self.list, marauth.language:Get("voices.browser.search"), function(text)
        self:SetQuery(text)
    end)

    self:LoadCatalogue()
    self:OpenDefaultPack()
end

--- Indexes the runtime catalogue into packs, categories and searchable phrase entries.
---@realm client
function PANEL:LoadCatalogue()
    marauth.voices:BuildIndex()

    self.revision = marauth.voices.revision
    self.packs = {}
    self.entries = {}

    for id, class in SortedPairs(marauth.voices.classes) do
        self.packs[id] = {
            id = id,
            name = class.name or id,
            phrases = {},
            categories = {},
            recordingCount = 0,
        }
    end

    for _, group in SortedPairs(marauth.voices.groups) do
        self:IndexGroup(group)
    end

    for _, pack in pairs(self.packs) do
        table.sort(pack.phrases, self.SortEntries)

        for _, category in pairs(pack.categories) do
            table.sort(category.entries, self.SortEntries)
        end
    end

    table.sort(self.entries, self.SortEntries)
end

--- Files one phrase group under its pack and under every category its recordings belong to.
---@realm client
---@param group table A phrase group from `marauth.voices.groups`.
function PANEL:IndexGroup(group)
    local pack = self.packs[group.classID]
    if ( !pack or !istable(group.variants) or group.variants[1] == nil ) then return end

    local haystack = {}
    local entry = {
        group = group,
        definition = group.variants[1],
        pack = pack,
        sortText = string.lower(group.trigger or ""),
    }

    for _, definition in ipairs(group.variants) do
        haystack[#haystack + 1] = definition.text .. " " .. definition.trigger .. " " .. definition.alias .. " " .. definition.category

        local category = pack.categories[definition.category]
        if ( !category ) then
            local groupName, name = SplitCategory(definition.category)
            category = {
                id = definition.category,
                group = groupName,
                name = name,
                entries = {},
            }
            pack.categories[definition.category] = category
        end

        if ( category.entries[#category.entries] == nil or category.entries[#category.entries].group != group ) then
            category.entries[#category.entries + 1] = {
                group = group,
                definition = definition,
                pack = pack,
                sortText = entry.sortText,
            }
        end
    end

    entry.haystack = string.lower(table.concat(haystack, " ") .. " " .. pack.name)
    pack.recordingCount = pack.recordingCount + #group.variants
    pack.phrases[#pack.phrases + 1] = entry
    self.entries[#self.entries + 1] = entry
end

--- Orders phrase entries alphabetically, falling back to the group key.
---@realm client
---@param a table
---@param b table
---@return boolean
function PANEL.SortEntries(a, b)
    if ( a.sortText == b.sortText ) then return a.group.key < b.group.key end

    return a.sortText < b.sortText
end

--- Opens the first pack the local character may speak with, or the pack list when there is none.
---@realm client
function PANEL:OpenDefaultPack()
    for id in SortedPairs(self.packs) do
        if ( marauth.voices:CanUse(LocalPlayer(), id) ) then
            self:Browse(id)
            return
        end
    end

    self:Browse()
end

--- Moves the list to a pack, a category inside it, or the top-level pack list, and rebuilds it.
---@realm client
---@param packID? string
---@param categoryID? string
function PANEL:Browse(packID, categoryID)
    self.packID = self.packs[packID] and packID or nil
    self.categoryID = self.packID and self.packs[self.packID].categories[categoryID] and categoryID or nil
    self:BuildList()
end

--- Applies a search query from the field and rebuilds the list.
---@realm client
---@param text string
function PANEL:SetQuery(text)
    text = string.lower(text or "")
    if ( text == self.query ) then return end

    self.query = text
    self:BuildList()
end

--- Removes every list panel below the search field and restarts the list's cascade.
---@realm client
function PANEL:ClearResults()
    for i = 1, #self.resultPanels do
        if ( IsValid(self.resultPanels[i]) ) then
            self.resultPanels[i]:Remove()
        end
    end

    self.resultPanels = {}
    self.rows = {}
    kit.ResetCounters(self.list)
end

--- Tracks a panel the list built, so the next rebuild removes it.
---@realm client
---@param panel Panel
---@return Panel panel
function PANEL:Track(panel)
    self.resultPanels[#self.resultPanels + 1] = panel
    return panel
end

--- Tracks a builder's output along with the holder a back link or action row sits in.
---@realm client
---@param panel Panel A back link or action button.
---@return Panel panel
function PANEL:TrackHolder(panel)
    self:Track(panel:GetParent())
    return panel
end

--- Rebuilds the list for the current scope and query.
---@realm client
function PANEL:BuildList()
    self:ClearResults()
    self.list:JumpTo(0)

    if ( self.query != "" ) then
        self:BuildSearch()
    elseif ( self.categoryID ) then
        self:BuildCategory()
    elseif ( self.packID ) then
        self:BuildPack()
    else
        self:BuildPacks()
    end
end

--- Lists every voice pack with its size, marking the ones the local character can use.
---@realm client
function PANEL:BuildPacks()
    local count = table.Count(self.packs)
    self:Track(kit.Section(self.list, marauth.language:Get("voices.browser.packs"), { trailing = tostring(count) }))

    if ( count == 0 ) then
        self:Track(kit.Empty(self.list, marauth.language:Get("voices.browser.nopacks.title"), marauth.language:Get("voices.browser.nopacks.body")))
        return
    end

    for id, pack in SortedPairsByMemberValue(self.packs, "name") do
        local row = self:Track(kit.Row(self.list, marauth.language:Translate(pack.name), marauth.language:GetPlural("voices.count.phrase", #pack.phrases) .. SEPARATOR .. marauth.language:GetPlural("voices.count.category", table.Count(pack.categories)), {
            onClick = function()
                self:Browse(id)
            end,
        }))

        if ( marauth.voices:CanUse(LocalPlayer(), id) ) then
            row:AddTrailing(vgui.Create("marauth.kit.tag")):SetTag(marauth.language:Get("voices.browser.tag.yours"), MARAUTH_COLOR_SUCCESS)
        end
    end
end

--- Lists one pack's categories, grouped under their chapter or set where they have one.
---@realm client
function PANEL:BuildPack()
    local pack = self.packs[self.packID]

    self:TrackHolder(kit.Back(self.list, marauth.language:Get("voices.browser.allpacks"), function()
        self:Browse()
    end))

    local grouped = {}
    local order = {}

    for _, category in pairs(pack.categories) do
        local key = category.group or ""
        if ( !grouped[key] ) then
            grouped[key] = {}
            order[#order + 1] = key
        end

        grouped[key][#grouped[key] + 1] = category
    end

    table.sort(order)

    for i = 1, #order do
        local categories = grouped[order[i]]
        table.sort(categories, function(a, b) return a.name < b.name end)

        local title = order[i] != "" and order[i] or ( #order == 1 and marauth.language:Translate(pack.name) or marauth.language:Get("voices.browser.other") )
        self:Track(kit.Section(self.list, title, { trailing = tostring(#categories) }))

        for j = 1, #categories do
            local category = categories[j]
            self:Track(kit.Row(self.list, category.name, marauth.language:GetPlural("voices.count.phrase", #category.entries), {
                onClick = function()
                    self:Browse(self.packID, category.id)
                end,
            }))
        end
    end

    if ( order[1] == nil ) then
        self:Track(kit.Empty(self.list, marauth.language:Get("voices.browser.nothing.title"), marauth.language:Get("voices.browser.nothing.body")))
    end
end

--- Lists the phrases in the open category.
---@realm client
function PANEL:BuildCategory()
    local pack = self.packs[self.packID]
    local category = pack.categories[self.categoryID]

    self:TrackHolder(kit.Back(self.list, marauth.language:Translate(pack.name), function()
        self:Browse(self.packID)
    end))

    self:Track(kit.Section(self.list, category.group or marauth.language:Translate(pack.name), { trailing = marauth.language:GetPlural("voices.count.phrase", #category.entries) }))
    self:Track(kit.Body(self.list, category.name, MARAUTH_COLOR_WHITE_80, "marauth.kit.strong"))
    self:ShowEntries(category.entries, false)
end

--- Lists phrases matching the query, from the open pack or from every pack.
---@realm client
function PANEL:BuildSearch()
    local pack = self.packID and self.packs[self.packID]
    local source = pack and pack.phrases or self.entries
    local matches = {}

    for i = 1, #source do
        if ( string.find(source[i].haystack, self.query, 1, true) ) then
            matches[#matches + 1] = source[i]
        end
    end

    if ( pack ) then
        self:TrackHolder(kit.Back(self.list, marauth.language:Get("voices.browser.searchall"), function()
            self:Browse()
        end))
    end

    self:Track(kit.Section(self.list, pack and marauth.language:Translate(pack.name) or marauth.language:Get("voices.browser.allpacksearch"), { trailing = marauth.language:GetPlural("voices.count.match", #matches) }))

    if ( matches[1] == nil ) then
        self:Track(kit.Empty(self.list, marauth.language:Get("voices.browser.nomatch.title"), marauth.language:Get("voices.browser.nomatch.body")))
        return
    end

    self:ShowEntries(matches, true)
end

--- Shows phrase rows a page at a time, with an action that reveals the next page.
---@realm client
---@param entries table Phrase entries.
---@param bShowCategory boolean Whether each row names its category, and its pack when every pack is searched.
---@param first? number Index of the first entry to show; defaults to 1.
function PANEL:ShowEntries(entries, bShowCategory, first)
    first = first or 1

    local last = math.min(#entries, first + PAGE_SIZE - 1)
    for i = first, last do
        self:AddPhraseRow(entries[i], bShowCategory)
    end

    if ( last >= #entries ) then return end

    local actions = self:Track(kit.Actions(self.list))
    local remaining = math.min(PAGE_SIZE, #entries - last)

    kit.Action(actions, marauth.language:Get("voices.browser.showmore", remaining), function()
        actions:Remove()
        kit.ResetCounters(self.list)
        self:ShowEntries(entries, bShowCategory, last + 1)
    end, { tip = marauth.language:Get("voices.browser.showmore.tip"), tipBody = marauth.language:Get("voices.browser.showmore.body", last, #entries) })
end

--- Adds one phrase row to the list.
---@realm client
---@param entry table
---@param bShowCategory boolean
---@return Panel row
function PANEL:AddPhraseRow(entry, bShowCategory)
    local parts = {}

    if ( bShowCategory ) then
        if ( !self.packID ) then
            parts[#parts + 1] = marauth.language:Translate(entry.pack.name)
        end

        parts[#parts + 1] = marauth.voices:GetCategoryName(entry.definition.category)
    end

    parts[#parts + 1] = marauth.language:GetPlural("voices.count.recording", #entry.group.variants)

    local row = self:Track(kit.Row(self.list, entry.definition.text, table.concat(parts, SEPARATOR), {
        bSelected = self.selectedKey == entry.group.key,
        onClick = function()
            self:SelectPhrase(entry)
        end,
    }))

    self.rows[entry.group.key] = row

    return row
end

--- Opens a phrase in the detail.
---@realm client
---@param entry table
function PANEL:SelectPhrase(entry)
    marauth.voices:StopPreview()

    self.selectedKey = entry.group.key
    self.selectedEntry = entry
    self.selectedDefinition = entry.definition
    self:SyncSelection()

    self.split:ShowDetail(function(detail)
        self:BuildDetail(detail, entry)
    end)
end

--- Marks the selected phrase's row in the list.
---@realm client
function PANEL:SyncSelection()
    for key, row in pairs(self.rows) do
        if ( IsValid(row) ) then
            row:SetSelected(key == self.selectedKey)
        end
    end
end

--- Clears the selection when the detail is closed with its back link.
---@realm client
function PANEL:OnDetailClosed()
    marauth.voices:StopPreview()

    self.selectedKey = nil
    self.selectedEntry = nil
    self.selectedDefinition = nil
    self:SyncSelection()
end

--- Builds the detail for a phrase: its transcript, the selected recording's facts and preview, the chat action, and the list of its recordings.
---@realm client
---@param detail Panel The split's detail page.
---@param entry table
function PANEL:BuildDetail(detail, entry)
    local definition = self.selectedDefinition or entry.definition

    self.hero = detail:Hero(definition.text, marauth.language:Translate(entry.pack.name))

    detail:Section(marauth.language:Get("voices.browser.recording"))
    self.categoryDetail = detail:Detail(marauth.language:Get("voices.browser.category"), marauth.voices:GetCategoryName(definition.category))
    self.aliasDetail = detail:Detail(marauth.language:Get("voices.browser.alias"), definition.alias)
    self.lengthDetail = detail:Detail(marauth.language:Get("voices.browser.length"), FormatSeconds(definition.duration))

    self.progress = kit.Progress(detail, 0, marauth.language:Get("voices.browser.preview"), "", MARAUTH_COLOR_WHITE)
    self.progress:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    self.progressText = nil

    local actions = detail:Actions()
    self.previewButton = kit.Action(actions, marauth.language:Get("voices.browser.preview.play"), function()
        self:TogglePreview()
    end, {
        bPrimary = true,
        wide = kit.LabelWidth(kit.Spaced(marauth.language:Get("voices.browser.preview.stop")), "marauth.kit.button", ScreenScale(12)),
        tip = marauth.language:Get("voices.browser.preview"),
        tipBody = marauth.language:Get("voices.browser.preview.body"),
    })

    self.insertButton = kit.Action(actions, marauth.language:Get("voices.browser.insert"), function()
        self:InsertRecording()
    end, { tip = marauth.language:Get("voices.browser.insert"), tipBody = marauth.language:Get("voices.browser.insert.body") })

    self.permission = detail:Body("", MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    self.bAllowed = nil
    self.bPreviewing = nil

    self.variantRows = {}
    local variants = entry.group.variants

    if ( #variants > 1 ) then
        detail:Section(marauth.language:Get("voices.browser.recordings"), { trailing = tostring(#variants) })

        for i, variant in ipairs(variants) do
            self.variantRows[variant.id] = detail:Row(marauth.language:Get("voices.browser.recording.number", string.format("%02d", i)), variant.alias, {
                meta = FormatSeconds(variant.duration),
                bSelected = variant.id == definition.id,
                onClick = function()
                    self:SelectRecording(variant)
                end,
            })
        end
    end

    self:UpdateEligibility()
end

--- Switches the detail to one of the phrase's recordings in place.
---@realm client
---@param definition table
function PANEL:SelectRecording(definition)
    marauth.voices:StopPreview()

    self.selectedDefinition = definition

    if ( IsValid(self.hero) ) then
        self.hero:SetInfo(definition.text, self.selectedEntry and marauth.language:Translate(self.selectedEntry.pack.name))
    end

    if ( IsValid(self.categoryDetail) ) then
        self.categoryDetail:SetInfo(marauth.language:Get("voices.browser.category"), marauth.voices:GetCategoryName(definition.category))
        self.aliasDetail:SetInfo(marauth.language:Get("voices.browser.alias"), definition.alias)
        self.lengthDetail:SetInfo(marauth.language:Get("voices.browser.length"), FormatSeconds(definition.duration))
    end

    for id, row in pairs(self.variantRows or {}) do
        if ( IsValid(row) ) then
            row:SetSelected(id == definition.id)
        end
    end

    self.bAllowed = nil
    self:UpdateEligibility()
end

--- Locks the chat action and explains why when the local character cannot speak with the selected pack. Only touches the panels when the answer changes.
---@realm client
function PANEL:UpdateEligibility()
    if ( !self.selectedDefinition or !IsValid(self.insertButton) ) then return end

    local bAllowed = marauth.voices:CanUse(LocalPlayer(), self.selectedDefinition.classID)
    if ( bAllowed == self.bAllowed ) then return end

    self.bAllowed = bAllowed
    self.insertButton:SetLocked(!bAllowed)
    self.permission:SetText(bAllowed and marauth.language:Get("voices.browser.permission.allowed") or marauth.language:Get("voices.browser.permission.denied"))
end

--- Mirrors the private preview on the progress rail and the preview action.
---@realm client
function PANEL:UpdatePreview()
    if ( !IsValid(self.progress) or !self.selectedDefinition ) then return end

    local preview = marauth.voices.preview
    local bPlaying = preview != nil and preview.owner == self
    local duration = self.selectedDefinition.duration or 0
    local elapsed = bPlaying and IsValid(preview.channel) and preview.channel:GetTime() or 0

    self.progress:SetFraction(bPlaying and elapsed / math.max(duration, 0.1) or 0, !bPlaying)

    local text = marauth.language:Get("voices.browser.progress", FormatSeconds(elapsed), FormatSeconds(duration))
    if ( text != self.progressText ) then
        self.progressText = text
        self.progress:SetInfo(marauth.language:Get("voices.browser.preview"), text, MARAUTH_COLOR_WHITE)
    end

    if ( bPlaying != self.bPreviewing and IsValid(self.previewButton) ) then
        self.bPreviewing = bPlaying
        self.previewButton:SetAction(bPlaying and marauth.language:Get("voices.browser.preview.stop") or marauth.language:Get("voices.browser.preview.play"))
    end
end

--- Starts or stops a private preview of the selected recording.
---@realm client
function PANEL:TogglePreview()
    if ( !self.selectedDefinition ) then return end

    if ( marauth.voices.preview and marauth.voices.preview.owner == self ) then
        marauth.voices:StopPreview()
        return
    end

    marauth.voices:Preview(self, self.selectedDefinition.id)
end

--- Appends the exact recording alias to the chat draft without sending it, closing the menu to reveal the chat box.
---@realm client
function PANEL:InsertRecording()
    local definition = self.selectedDefinition
    if ( !definition or !marauth.voices:CanUse(LocalPlayer(), definition.classID) ) then return end

    local box = marauth.ui.chatbox
    if ( !IsValid(box) ) then return end

    marauth.voices:StopPreview()

    local draft = IsValid(box.entry) and box.entry:GetValue() or ""
    if ( IsValid(marauth.ui.tab) ) then marauth.ui.tab:Close() end

    box:SetActive(true)
    box.entry:SetText(draft .. ( draft != "" and " " or "" ) .. definition.alias)
    box.entry:SetCaretPos(#box.entry:GetValue())
    box.entry:RequestFocus()
end

--- Reloads the catalogue when registrations changed while the page is open, returning the list to the open pack.
---@realm client
function PANEL:ReloadCatalogue()
    marauth.voices:StopPreview()

    self.selectedKey = nil
    self.selectedEntry = nil
    self.selectedDefinition = nil
    self.split:ClearDetail()

    self:LoadCatalogue()
    self:Browse(self.packID, self.categoryID)
end

function PANEL:Think()
    if ( self.revision != marauth.voices.revision ) then
        self:ReloadCatalogue()
    end

    self:UpdateEligibility()
    self:UpdatePreview()
end

--- Stops a private preview this page started, so closing Help never leaves one playing.
---@realm client
function PANEL:OnRemove()
    if ( marauth.voices.preview and marauth.voices.preview.owner == self ) then
        marauth.voices:StopPreview()
    end
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.help.voices", PANEL, "EditablePanel")
