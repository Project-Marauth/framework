--- The Records section of the admin panel: everyone online, everyone under a restriction, everyone sanctioned recently and anyone a search finds, beside the profile of whoever is picked. The section itself is registered in `shared/sections/moderation.lua`, shared, because the server needs the definition to gate its net handlers; this file only supplies the panel the registry names.
---@realm client

local moderation = marauth.admin.moderation
local kit = marauth.kit

--- Seconds of quiet typing before the search reaches everyone who has ever joined.
local SEARCH_DELAY = 0.45

--- Shortest search sent to the server. Anything shorter only filters the list.
local SEARCH_MIN = 3

--- Seconds between two directory refreshes asked for because somebody new turned up restricted.
local DIRECTORY_INTERVAL = 2

--- Filter chips across the top of the list. `id` doubles as the predicate key in `PASSES`.
local FILTERS = {
    { id = "all",        name = "@admin.panel.moderation.filter.all.name",        color = MARAUTH_COLOR_WHITE,   description = "@admin.panel.moderation.filter.all.description" },
    { id = "online",     name = "@admin.panel.moderation.filter.online.name",     color = MARAUTH_COLOR_SUCCESS, description = "@admin.panel.moderation.filter.online.description" },
    { id = "restricted", name = "@admin.panel.moderation.filter.restricted.name", color = MARAUTH_COLOR_ERROR,   description = "@admin.panel.moderation.filter.restricted.description" },
    { id = "recent",     name = "@admin.panel.moderation.filter.recent.name",     color = MARAUTH_COLOR_WARNING, description = "@admin.panel.moderation.filter.recent.description" },
}

local PASSES = {
    all = function() return true end,
    online = function(person) return person.bOnline == true end,
    restricted = function(person) return next(moderation:GetStanding(person.steamID64)) != nil end,
    recent = function(person) return ( person.lastAt or 0 ) > 0 end,
}

local ViewBase = baseclass.Get("marauth.admin.listview")

--- Whether a panel and every panel holding it are visible. `Panel:IsVisible` only answers for the panel itself.
---@realm client
---@param panel Panel
---@return boolean bShown
local function isShown(panel)
    while ( IsValid(panel) ) do
        if ( !panel:IsVisible() ) then return false end

        panel = panel:GetParent()
    end

    return true
end

---@class marauth.admin.section.records : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.recordFilter = "all"
    self.entries = {}
    self.entriesFrame = -1
    self.nextDirectory = 0

    self.split:SetEmptyText(marauth.language:Get("admin.panel.moderation.split.empty.title"), marauth.language:Get("admin.panel.moderation.split.empty.body"))

    kit.Tip(self.status, marauth.language:Get("admin.panel.moderation.list.title"), marauth.language:Get("admin.panel.moderation.list.body"))

    local search = self:SetupSearch(marauth.language:Get("admin.panel.moderation.search.placeholder"), marauth.language:Get("admin.panel.moderation.search.body"))
    search.OnEnter = function(this)
        self.searchAt = nil
        moderation:RequestSearch(this:GetValue())
    end

    self:SetupFilters(FILTERS)
    self:FinishHeader()

    self:ListenFor("OnRecordsDirectoryUpdated")
    self:ListenFor("OnRecordsSearchUpdated")
    self:ListenFor("OnRecordsProfileUpdated")
    self:ListenFor("OnRecordsStandingUpdated")
    self:ListenFor("OnRecordsPlatformState")

    self.focusHook = "marauth.admin.section.records." .. tostring(self)
    hook.Add("OnRecordsFocusRequested", self.focusHook, function(steamID64)
        if ( !IsValid(self) ) then
            hook.Remove("OnRecordsFocusRequested", self.focusHook)
            return
        end

        return self:OnFocusRequested(steamID64)
    end)

    moderation:RequestDirectory()
    self:Populate(true)

    if ( marauth.util:IsSteamID64(moderation.pendingFocus) ) then
        self:FocusPerson(moderation.pendingFocus)
    end
end

--- Sends the search to the server once typing pauses.
---@realm client
function PANEL:Think()
    if ( !self.searchAt or RealTime() < self.searchAt ) then return end

    self.searchAt = nil

    local text = IsValid(self.searchEntry) and string.Trim(self.searchEntry:GetValue()) or ""
    if ( #text < SEARCH_MIN or text == moderation.search.text ) then return end

    moderation:RequestSearch(text)
end

function PANEL:OnRemove()
    ViewBase.OnRemove(self)

    hook.Remove("OnRecordsFocusRequested", self.focusHook)
end

--- Filters the list at once and queues the wider search for when typing pauses.
---@realm client
---@param text string
function PANEL:SetSearch(text)
    self.entriesFrame = -1
    ViewBase.SetSearch(self, text)

    self.searchAt = RealTime() + SEARCH_DELAY
end

--- Opens one person's profile, adding them to the list first when nothing else has put them there.
---@realm client
---@param steamID64 string
function PANEL:FocusPerson(steamID64)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    moderation.pendingFocus = nil
    self.focused = steamID64
    self.entriesFrame = -1

    self:Populate(false)
    self:SelectEntry(steamID64)
end

--- Takes a request to show somebody, when this section is the one on screen.
---@realm client
---@param steamID64? string
---@return boolean|nil bHandled
function PANEL:OnFocusRequested(steamID64)
    if ( !isShown(self) ) then return end

    if ( marauth.util:IsSteamID64(steamID64) ) then
        self:FocusPerson(steamID64)
    end

    return true
end

--- Folds everyone the section knows about into one list, one entry per account, with the most useful facts from wherever each was seen. Built once a frame, since the base asks for it more than once per refresh.
---@realm client
---@return table entries
function PANEL:GetEntries()
    if ( self.entriesFrame == FrameNumber() ) then return self.entries end

    local byID = {}
    local entries = {}

    local function add(person)
        if ( !istable(person) or !marauth.util:IsSteamID64(person.steamID64) ) then return end

        local entry = byID[person.steamID64]
        if ( !entry ) then
            entry = { steamID64 = person.steamID64, name = "" }
            byID[person.steamID64] = entry
            entries[#entries + 1] = entry
        end

        for key, value in pairs(person) do
            if ( key == "standing" ) then continue end

            if ( entry[key] == nil or entry[key] == "" ) then
                entry[key] = value
            end
        end
    end

    for _, client in player.Iterator() do
        if ( !IsValid(client) or client:IsBot() ) then continue end

        add({ steamID64 = client:SteamID64(), name = client:SteamName(), characterName = client:GetName(), bOnline = true })
    end

    local directory = moderation.directory

    for i = 1, #directory.restricted do
        add(directory.restricted[i])
    end

    for i = 1, #directory.recent do
        add(directory.recent[i])
    end

    local search = moderation.search
    if ( search.text != "" and string.lower(search.text) == self.search ) then
        for i = 1, #search.people do
            local person = table.Copy(search.people[i])
            person.bSearchHit = true
            add(person)
        end
    end

    if ( self.focused ) then
        local profile = moderation:GetProfile(self.focused)
        add({ steamID64 = self.focused, name = profile and profile.data and profile.data.name or "" })
    end

    table.sort(entries, function(a, b)
        if ( ( a.bOnline == true ) != ( b.bOnline == true ) ) then return a.bOnline == true end

        local aRestricted = next(moderation:GetStanding(a.steamID64)) != nil
        local bRestricted = next(moderation:GetStanding(b.steamID64)) != nil
        if ( aRestricted != bRestricted ) then return aRestricted end

        local aTime = math.max(a.lastAt or 0, a.lastJoin or 0)
        local bTime = math.max(b.lastAt or 0, b.lastJoin or 0)
        if ( aTime != bTime ) then return aTime > bTime end

        return string.lower(moderation:GetPersonName(a)) < string.lower(moderation:GetPersonName(b))
    end)

    self.entries = entries
    self.entriesFrame = FrameNumber()

    return entries
end

function PANEL:GetEntryKey(person)
    return person.steamID64
end

function PANEL:PassesFilter(person)
    return ( PASSES[self.filter] or PASSES.all )(person)
end

function PANEL:MatchesSearch(person)
    if ( self.search == "" ) then return true end
    if ( person.bSearchHit or person.steamID64 == self.focused ) then return true end

    local haystack = string.lower(person.steamID64 .. " " .. ( person.name or "" ) .. " " .. ( person.characterName or "" ) .. " " .. ( person.alias or "" ))

    return string.find(haystack, self.search, 1, true) != nil
end

--- The second line of a person's row: who they are playing, or what happened to them last, or when they were last seen.
---@realm client
---@param person table
---@return string line
function PANEL:DescribePerson(person)
    if ( person.bOnline ) then
        local character = isstring(person.characterName) and person.characterName != "" and person.characterName != person.name and person.characterName or nil

        return character and marauth.language:Get("admin.panel.moderation.person.playing", character) or marauth.language:Get("admin.panel.moderation.standing.online")
    end

    if ( ( person.lastAt or 0 ) > 0 ) then
        local def = moderation:GetKind(person.lastKind)

        return marauth.language:Get("admin.panel.pair", def and marauth.language:Translate(def.name) or marauth.language:Get("admin.panel.access.section.record"), kit.RelativeTime(person.lastAt))
    end

    if ( isstring(person.alias) and person.alias != "" ) then
        return marauth.language:Get("admin.panel.moderation.person.alias", person.alias)
    end

    if ( ( person.lastJoin or 0 ) > 0 ) then
        return marauth.language:Get("admin.panel.moderation.person.lastseen", kit.RelativeTime(person.lastJoin))
    end

    return person.steamID64
end

--- Docks one person's row: their avatar, their name, a line about them, and the most severe thing they are under.
---@realm client
---@param person table
---@return Panel row
function PANEL:BuildRow(person)
    local tag, accent = moderation:GetStandingTag(person.steamID64)
    local name = moderation:GetPersonName(person)

    return self:AddRow(name, self:DescribePerson(person), {
        steamID64 = person.steamID64,
        tag = tag,
        tagAccent = accent,
        tip = name,
        tipBody = person.steamID64,
    })
end

function PANEL:BuildDetail(page, person)
    moderation:BuildProfileDetail(page, person, self)
end

--- Opens a person and asks for their profile, unless a fresh one is already here.
---@realm client
---@param key string
function PANEL:SelectEntry(key)
    ViewBase.SelectEntry(self, key)

    if ( self.selectedKey == key ) then
        moderation:RequestProfile(key)
    end
end

--- Refreshes the list for anything that changes who is listed or how they read, and only the open profile when its own data arrives.
---@realm client
---@param event string
---@param subject? any
function PANEL:OnListenedEvent(event, subject)
    if ( event == "OnRecordsProfileUpdated" and subject != self.focused ) then
        if ( subject == self.selectedKey ) then
            self:RefreshDetail()
        end

        return
    end

    if ( event == "OnRecordsStandingUpdated" ) then
        if ( !self:FindEntry(subject) and RealTime() >= self.nextDirectory ) then
            self.nextDirectory = RealTime() + DIRECTORY_INTERVAL
            moderation:RequestDirectory()
        end

        if ( subject == self.selectedKey ) then
            moderation:RequestProfile(subject)
        end
    end

    if ( event == "OnRecordsPlatformState" and self.selectedKey ) then
        moderation:RequestProfile(self.selectedKey, true)
    end

    self.entriesFrame = -1
    self:Populate(false)
end

function PANEL:GetEmptyText()
    if ( !moderation.directory.bLoaded ) then
        return marauth.language:Get("admin.panel.access.loading.title"), marauth.language:Get("admin.panel.moderation.records.loading")
    end

    if ( self.search != "" ) then
        if ( moderation.search.bPending ) then
            return marauth.language:Get("admin.panel.moderation.searching.title"), marauth.language:Get("admin.panel.moderation.searching.body")
        end

        return marauth.language:Get("admin.panel.access.nomatch.title"), marauth.language:Get(#self.search < SEARCH_MIN and "admin.panel.moderation.records.short" or "admin.panel.moderation.records.nomatch")
    end

    if ( self.filter == "restricted" ) then return marauth.language:Get("admin.panel.moderation.restricted.title"), marauth.language:Get("admin.panel.moderation.restricted.body") end
    if ( self.filter == "recent" ) then return marauth.language:Get("admin.panel.moderation.recent.title"), marauth.language:Get("admin.panel.moderation.recent.body") end

    return marauth.language:Get("admin.panel.moderation.nobody.title"), marauth.language:Get("admin.panel.moderation.nobody.body")
end

--- Rewrites the state line: whether the website's records are in reach, and how many people the list holds.
---@realm client
function PANEL:RefreshStatus()
    local restricted = 0
    local online = 0

    for _, person in ipairs(self:GetEntries()) do
        if ( person.bOnline ) then online = online + 1 end
        if ( next(moderation:GetStanding(person.steamID64)) != nil ) then restricted = restricted + 1 end
    end

    local bPlatform = moderation.bPlatformAvailable
    local body = marauth.language:Get(bPlatform and "admin.panel.moderation.status.connected.body" or "admin.panel.moderation.status.offline.body")

    self.status:SetInfo(marauth.language:Get(bPlatform and "admin.panel.moderation.status.connected" or "admin.panel.moderation.status.offline"), bPlatform and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WARNING, body, marauth.language:Get("admin.panel.moderation.status.counts", online, restricted, #moderation.directory.recent))
    self.status:SetPulse(!moderation.directory.bLoaded)
end

function PANEL:GetCount()
    local restricted = 0

    for _, person in ipairs(self:GetEntries()) do
        if ( next(moderation:GetStanding(person.steamID64)) != nil ) then restricted = restricted + 1 end
    end

    return restricted > 0 and restricted or nil
end

vgui.Register("marauth.admin.section.records", PANEL, "marauth.admin.listview")
