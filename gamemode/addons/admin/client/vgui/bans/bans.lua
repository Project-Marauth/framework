--- The Bans section of the admin panel: what the ban list holds, a searchable and filterable list of it beside the record of whichever ban is picked, and the ways in and out. The section itself is registered in `shared/sections/bans.lua`, shared, because the server needs the definition to gate its net handlers; this file only supplies the panel the registry names.
---@realm client

local ban = marauth.ban
local kit = marauth.kit

--- Filter chips across the top of the list. `id` doubles as the predicate key in `PASSES`.
local FILTERS = {
    { id = "all",       name = "@admin.panel.bans.filter.all.name",       color = MARAUTH_COLOR_WHITE,   description = "@admin.panel.bans.filter.all.description" },
    { id = "steamid",   name = "@admin.panel.bans.filter.steamid.name",  color = MARAUTH_COLOR_ERROR,   description = "@admin.panel.bans.filter.steamid.description" },
    { id = "device",    name = "@admin.panel.bans.filter.device.name",   color = MARAUTH_COLOR_WARNING, description = "@admin.panel.bans.filter.device.description" },
    { id = "ip",        name = "@admin.panel.bans.filter.ip.name", color = MARAUTH_COLOR_INFO,    description = "@admin.panel.bans.filter.ip.description" },
    { id = "automatic", name = "@admin.panel.bans.filter.automatic.name", color = MARAUTH_COLOR_GRAY_LIGHT, description = "@admin.panel.bans.filter.automatic.description" },
}

local PASSES = {
    all       = function() return true end,
    steamid   = function(entry) return entry.kind == MARAUTH_BAN_KIND_STEAMID end,
    device    = function(entry) return entry.kind == MARAUTH_BAN_KIND_DEVICE end,
    ip        = function(entry) return entry.kind == MARAUTH_BAN_KIND_IP end,
    automatic = function(entry) return entry.source != MARAUTH_BAN_SOURCE_STAFF end,
}

--- What to show when a filter turns up nothing, so an empty list always says why it is empty.
local EMPTIES = {
    all       = "admin.panel.bans.empty.all",
    steamid   = "admin.panel.bans.empty.steamid",
    device    = "admin.panel.bans.empty.device",
    ip        = "admin.panel.bans.empty.ip",
    automatic = "admin.panel.bans.empty.automatic",
}

local ViewBase = baseclass.Get("marauth.admin.listview")

---@class marauth.admin.section.bans : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.split:SetEmptyText(marauth.language:Get("admin.panel.bans.split.empty.title"), marauth.language:Get("admin.panel.bans.split.empty.body"))

    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_BAN_ADD) ) then
        self:AddAction(marauth.language:Get("admin.panel.bans.action.ban"), function()
            ban:OpenAddDialog()
        end, { accent = MARAUTH_COLOR_ERROR, tip = marauth.language:Get("admin.panel.bans.action.ban"), tipBody = marauth.language:Get("admin.panel.bans.action.ban.body") })
    end

    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_BAN_BULK) ) then
        self:AddAction(marauth.language:Get("admin.panel.bans.action.batch"), function()
            self:OpenBulkPicker()
        end, { accent = MARAUTH_COLOR_WARNING, tip = marauth.language:Get("admin.panel.bans.action.batch"), tipBody = marauth.language:Get("admin.panel.bans.action.batch.body") })
    end

    kit.Tip(self.status, marauth.language:Get("admin.panel.bans.list.title"), marauth.language:Get("admin.panel.bans.list.body"))

    self:SetupSearch(marauth.language:Get("admin.panel.bans.search.placeholder"), marauth.language:Get("admin.panel.bans.search.body"))
    self:SetupFilters(FILTERS)
    self:FinishHeader()
    self:ListenFor("OnBanListUpdated")
    self:ListenFor("OnBanHistoryUpdated")

    ban:RequestAll()
    self:Populate(true)
end

function PANEL:GetEntries()
    return ban.stored or {}
end

function PANEL:GetEntryKey(entry)
    return tostring(entry.kind) .. ":" .. tostring(entry.target)
end

function PANEL:PassesFilter(entry)
    return ( PASSES[self.filter] or PASSES.all )(entry)
end

function PANEL:MatchesSearch(entry)
    if ( self.search == "" ) then return true end

    local haystack = string.lower(entry.target .. " " .. entry.name .. " " .. entry.reason .. " " .. entry.source .. " " .. entry.steamID64)

    return string.find(haystack, self.search, 1, true) != nil
end

--- Docks one ban row: avatar where there is an account behind it, the name it is listed under, a deadline that counts down, and the kind tag.
---@realm client
---@param entry table
---@return Panel row
function PANEL:BuildRow(entry)
    local kindLabel, accent = ban:GetKindStyle(entry)
    local headline = ban:GetHeadline(entry)

    local row = self:AddRow(headline, ban:DescribeLine(entry), {
        steamID64 = entry.steamID64,
        tag = kindLabel,
        tagAccent = accent,
        tip = headline,
        tipBody = ban:DescribeEntry(entry),
    })

    row:SetTicker(function(this)
        this:SetSecondary(ban:DescribeLine(entry))
    end)

    return row
end

function PANEL:BuildDetail(page, entry)
    ban:BuildEntryDetail(page, entry)
end

--- Selects a ban and asks the server for the account's whole record, lifted and lapsed bans included, to show beneath it.
---@realm client
---@param key string
function PANEL:SelectEntry(key)
    ViewBase.SelectEntry(self, key)

    local entry = self:FindEntry(key)
    if ( !entry or !marauth.util:IsSteamID64(entry.steamID64) ) then return end

    ban:RequestHistory(entry.steamID64)
end

--- Refreshes the list when the ban list syncs, and only the open record when its account's history arrives.
---@realm client
---@param event string
---@param steamID64? string
function PANEL:OnListenedEvent(event, steamID64)
    if ( event != "OnBanHistoryUpdated" ) then
        self:Populate(false)
        return
    end

    local entry = self:FindEntry(self.selectedKey)
    if ( !entry or entry.steamID64 != steamID64 ) then return end

    self:RefreshDetail()
end

function PANEL:GetEmptyText()
    if ( !ban.bReady ) then
        return marauth.language:Get("admin.panel.access.loading.title"), marauth.language:Get("admin.panel.bans.loading.body")
    end

    if ( self.search != "" ) then
        return marauth.language:Get("admin.panel.access.nomatch.title"), marauth.language:Get("admin.panel.access.nomatch.body")
    end

    return marauth.language:Get("admin.panel.empty.nothing"), marauth.language:Get(EMPTIES[self.filter] or EMPTIES.all)
end

--- Rewrites the ban list's state line and readout.
---@realm client
function PANEL:RefreshStatus()
    local meta, metaColor = marauth.language:Get("admin.panel.bans.status.loading"), MARAUTH_COLOR_WARNING

    if ( ban.bReady ) then
        local counts = ban:GetCounts()
        meta = marauth.language:Get("admin.panel.bans.status.counts", counts.total, counts.steamid, counts.device, counts.ip)
        metaColor = nil
    end

    self.status:SetInfo(marauth.language:Get("admin.panel.bans.status.title"), ban.bReady and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WARNING, marauth.language:Get("admin.panel.bans.status.body"), meta, metaColor)
    self.status:SetPulse(!ban.bReady)
end

function PANEL:GetCount()
    if ( !ban.bReady ) then return nil end

    return #( ban.stored or {} )
end

--- Raises a picker listing every source that currently has bans behind it, so a batch can be lifted without anybody having to remember the exact stamp a detector writes.
---@realm client
function PANEL:OpenBulkPicker()
    local sources = {}
    local order = {}

    for i = 1, #ban.stored do
        local source = ban.stored[i].source
        if ( source == MARAUTH_BAN_SOURCE_STAFF ) then continue end

        if ( !sources[source] ) then
            sources[source] = 0
            order[#order + 1] = source
        end

        sources[source] = sources[source] + 1
    end

    if ( #order == 0 ) then
        marauth.notifications:Add(marauth.language:Get("admin.panel.bans.bulk.none"), 5, MARAUTH_TYPE_INFO)
        return
    end

    table.sort(order)

    local modal = kit.Modal(marauth.language:Get("admin.panel.bans.action.batch"), ScreenScale(170), ScreenScale(48) + math.min(#order, 8) * ScreenScale(12))

    local body = modal:Add("marauth.kit.page")
    body:Dock(FILL)
    body:SetEdgePadding(0, 0)
    body:Body(marauth.language:Get("admin.panel.bans.bulk.hint"), MARAUTH_COLOR_WHITE_50, "marauth.kit.small")

    for i = 1, #order do
        local source = order[i]
        local count = sources[source]

        body:Row(source, nil, {
            meta = marauth.language:GetPlural("admin.panel.bans.count", count),
            accent = MARAUTH_COLOR_WARNING,
            onClick = function()
                modal:Close()
                ban:ConfirmBulk(source)
            end,
        })
    end
end

vgui.Register("marauth.admin.section.bans", PANEL, "marauth.admin.listview")
