--- The Access section of the admin panel: whether the server is open or closed and the switch that changes it, a searchable and filterable roster beside the record of whichever account is picked, and the ways into the dialogs. The section itself is registered in `shared/access/section.lua`, shared, because the server needs the definition to gate its net handlers; this file only supplies the panel the registry names.
---@realm client

local access = marauth.admin.access
local kit = marauth.kit

--- Filter chips across the top of the roster. `id` doubles as the predicate key in `PASSES`.
local FILTERS = {
    { id = "all",     name = "@admin.panel.access.filter.all.name",     color = MARAUTH_COLOR_WHITE,   description = "@admin.panel.access.filter.all.description" },
    { id = "allow",   name = "@admin.panel.access.filter.allow.name", color = MARAUTH_COLOR_SUCCESS, description = "@admin.panel.access.filter.allow.description" },
    { id = "deny",    name = "@admin.panel.access.filter.deny.name",  color = MARAUTH_COLOR_ERROR,   description = "@admin.panel.access.filter.deny.description" },
    { id = "expired", name = "@admin.panel.access.filter.expired.name", color = MARAUTH_COLOR_WARNING, description = "@admin.panel.access.filter.expired.description" },
}

local PASSES = {
    all = function() return true end,
    allow = function(entry) return entry.type == MARAUTH_ACCESS_TYPE_ALLOW and access:IsEntryActive(entry) end,
    deny = function(entry) return entry.type == MARAUTH_ACCESS_TYPE_DENY and access:IsEntryActive(entry) end,
    expired = function(entry) return !access:IsEntryActive(entry) end,
}

--- What to show when a filter turns up nothing, so an empty roster always says why it is empty.
local EMPTIES = {
    all     = "admin.panel.access.empty.all",
    allow   = "admin.panel.access.empty.allow",
    deny    = "admin.panel.access.empty.deny",
    expired = "admin.panel.access.empty.expired",
}

---@class marauth.admin.section.access : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.split:SetEmptyText(marauth.language:Get("admin.panel.access.split.empty.title"), marauth.language:Get("admin.panel.access.split.empty.body"))

    self:AddAction(marauth.language:Get("admin.panel.access.action.add"), function()
        access:OpenAddDialog()
    end, { tip = marauth.language:Get("admin.panel.access.action.add.tip"), tipBody = marauth.language:Get("admin.panel.access.action.add.body") })

    self:AddAction(marauth.language:Get("admin.panel.access.action.batch"), function()
        access:OpenBatchDialog()
    end, { tip = marauth.language:Get("admin.panel.access.action.batch.tip"), tipBody = marauth.language:Get("admin.panel.access.action.batch.body") })

    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()
    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_ACCESS_TOGGLE) ) then
        self.toggleButton = self:AddAction(marauth.language:Get("admin.panel.access.action.close"), function()
            access:ConfirmToggle(!access.bEnforce)
        end)
    end

    self:AddAction(marauth.language:Get("admin.panel.access.action.how"), function()
        access:OpenInfoDialog()
    end, { tip = marauth.language:Get("admin.panel.access.action.how"), tipBody = marauth.language:Get("admin.panel.access.action.how.body") })

    kit.Tip(self.status, marauth.language:Get("admin.panel.access.enforcement.title"), marauth.language:Get("admin.panel.access.enforcement.body"))

    self:SetupSearch(marauth.language:Get("admin.panel.access.search.placeholder"), marauth.language:Get("admin.panel.access.search.body"))
    self:SetupFilters(FILTERS)
    self:FinishHeader()
    self:ListenFor("OnAccessUpdated")

    access:RequestAll()
    self:Populate(true)
end

function PANEL:GetEntries()
    return access.stored
end

function PANEL:GetEntryKey(entry)
    return entry.steamID64 .. ":" .. tostring(entry.type)
end

function PANEL:PassesFilter(entry)
    return ( PASSES[self.filter] or PASSES.all )(entry)
end

--- Whether an entry matches the search term. The Steam name is searched alongside the stored one, so an account whose row still says nothing but its id is still findable by the name the panel is showing for it.
---@realm client
---@param entry table
---@return boolean bMatches
function PANEL:MatchesSearch(entry)
    if ( self.search == "" ) then return true end

    local haystack = string.lower(entry.steamID64 .. " " .. entry.name .. " " .. entry.reason .. " " .. ( access:GetSteamName(entry.steamID64) or "" ))

    return string.find(haystack, self.search, 1, true) != nil
end

--- Docks one roster row: avatar, the best name known, a deadline that counts down, and the state tag. The Steam name lookup rewrites the name once it answers.
---@realm client
---@param entry table
---@return Panel row
function PANEL:BuildRow(entry)
    local state, accent = access:GetEntryState(entry)
    local name = access:GetDisplayName(entry)

    local row = self:AddRow(name, access:DescribeEntryLine(entry), {
        steamID64 = entry.steamID64,
        tag = state,
        tagAccent = accent,
        tip = name,
        tipBody = access:DescribeEntry(entry),
    })

    row:SetTicker(function(this)
        this:SetSecondary(access:DescribeEntryLine(entry))
    end)

    access:ResolveName(entry.steamID64, function(resolved)
        if ( IsValid(row) ) then
            row:SetPrimary(resolved)
        end
    end)

    return row
end

function PANEL:BuildDetail(page, entry)
    access:BuildEntryDetail(page, entry)
end

--- The empty state for the current filter, saying which of the three reasons the roster is empty for.
---@realm client
---@return string title
---@return string body
function PANEL:GetEmptyText()
    if ( !access.bReady ) then
        return marauth.language:Get("admin.panel.access.loading.title"), marauth.language:Get("admin.panel.access.loading.body")
    end

    if ( self.search != "" ) then
        return marauth.language:Get("admin.panel.access.nomatch.title"), marauth.language:Get("admin.panel.access.nomatch.body")
    end

    return marauth.language:Get("admin.panel.empty.nothing"), marauth.language:Get(EMPTIES[self.filter] or EMPTIES.all)
end

--- Rewrites the open or closed state, the roster readout and the switch's label.
---@realm client
function PANEL:RefreshStatus()
    local bClosed = access.bEnforce
    local meta, metaColor = marauth.language:Get("admin.panel.access.status.loading"), MARAUTH_COLOR_WARNING

    if ( access.bReady ) then
        local counts = access:GetCounts()
        meta = marauth.language:Get("admin.panel.access.status.counts", counts.total, counts.allow, counts.deny, counts.expired)
        metaColor = nil
    end

    self.status:SetInfo(marauth.language:Get(bClosed and "admin.panel.access.status.closed" or "admin.panel.access.status.open"), bClosed and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_SUCCESS, marauth.language:Get(bClosed and "admin.panel.access.status.closed.body" or "admin.panel.access.status.open.body"), meta, metaColor)
    self.status:SetPulse(!access.bReady)

    if ( !IsValid(self.toggleButton) ) then return end

    self.toggleButton:SetAction(marauth.language:Get(bClosed and "admin.panel.access.action.open" or "admin.panel.access.action.close"), bClosed and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR)
    kit.Tip(self.toggleButton, marauth.language:Get(bClosed and "admin.panel.access.action.open" or "admin.panel.access.action.close"), marauth.language:Get(bClosed and "admin.panel.access.toggle.open.body" or "admin.panel.access.toggle.close.body"))
    self.actions:InvalidateLayout()
end

function PANEL:GetCount()
    if ( !access.bReady ) then return nil end

    return #access.stored
end

vgui.Register("marauth.admin.section.access", PANEL, "marauth.admin.listview")
