--- The Anti-Cheat section of the admin panel: whether detections may act, a searchable and filterable list of what is currently flagged beside the evidence behind whichever flag is picked, and the ways to excuse an account or link two that share a machine. Registered only when the admin addon is present, for the reason set out in `shared/section.lua`.
---@realm client

if ( !istable(marauth.admin) or !isfunction(marauth.admin.RegisterSection) ) then return end

local anticheat = marauth.anticheat
local kit = marauth.kit

--- Filter chips across the top. `id` doubles as the predicate key in `PASSES`.
local FILTERS = {
    { id = "all",      name = "anticheat.filter.all.name",      color = MARAUTH_COLOR_WHITE,   description = "anticheat.filter.all.description" },
    { id = "evasion",  name = "anticheat.filter.evasion.name",  color = MARAUTH_COLOR_ERROR,   description = "anticheat.filter.evasion.description" },
    { id = "proxy",    name = "anticheat.filter.proxy.name",    color = MARAUTH_COLOR_WARNING, description = "anticheat.filter.proxy.description" },
    { id = "identity", name = "anticheat.filter.identity.name", color = MARAUTH_COLOR_INFO,    description = "anticheat.filter.identity.description" },
    { id = "profile",  name = "anticheat.filter.profile.name",  color = MARAUTH_COLOR_GRAY_LIGHT, description = "anticheat.filter.profile.description" },
}

local GROUPS = {
    [MARAUTH_ANTICHEAT_FLAG_EVASION]     = "evasion",
    [MARAUTH_ANTICHEAT_FLAG_ALT]         = "evasion",
    [MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE] = "evasion",
    [MARAUTH_ANTICHEAT_FLAG_VPN]         = "proxy",
    [MARAUTH_ANTICHEAT_FLAG_WIPE]        = "identity",
    [MARAUTH_ANTICHEAT_FLAG_FORGED]      = "identity",
    [MARAUTH_ANTICHEAT_FLAG_SILENT]      = "identity",
    [MARAUTH_ANTICHEAT_FLAG_PROFILE]     = "profile",
}

--- What to show when a filter turns up nothing, so an empty list always says why it is empty.
local EMPTIES = {
    all      = "anticheat.empty.all",
    evasion  = "anticheat.empty.evasion",
    proxy    = "anticheat.empty.proxy",
    identity = "anticheat.empty.identity",
    profile  = "anticheat.empty.profile",
}

--- The filter chips with their names and descriptions resolved in the player's language.
---@realm client
---@return table filters
local function buildFilters()
    local filters = {}

    for i = 1, #FILTERS do
        local filter = FILTERS[i]
        filters[i] = {
            id = filter.id,
            name = marauth.language:Get(filter.name),
            color = filter.color,
            description = marauth.language:Get(filter.description),
        }
    end

    return filters
end

---@class marauth.admin.section.anticheat : marauth.admin.listview
local PANEL = {}

function PANEL:Init()
    self.split:SetEmptyText(marauth.language:Get("anticheat.nopick.title"), marauth.language:Get("anticheat.nopick.body"))

    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_MANAGE) ) then
        self.toggleButton = self:AddAction(marauth.language:Get("anticheat.action.start"), function()
            net.Start("marauth.anticheat.toggle")
                net.WriteBool(!anticheat.bEnforce)
            net.SendToServer()
        end)

        self:AddAction(marauth.language:Get("anticheat.action.link"), function()
            self:OpenLinkDialog()
        end, { tip = marauth.language:Get("anticheat.action.link"), tipBody = marauth.language:Get("anticheat.link.tip") })
    end

    kit.Tip(self.status, marauth.language:Get("anticheat.status.title"), marauth.language:Get("anticheat.status.tip"))

    self:SetupSearch(marauth.language:Get("anticheat.search.placeholder"), marauth.language:Get("anticheat.search.hint"))
    self:SetupFilters(buildFilters())
    self:FinishHeader()
    self:ListenFor("OnAnticheatUpdated")

    anticheat:RequestAll()
    self:Populate(true)
end

function PANEL:GetEntries()
    return anticheat.flags or {}
end

function PANEL:GetEntryKey(flag)
    return flag.steamID64 .. ":" .. tostring(flag.kind)
end

function PANEL:PassesFilter(flag)
    if ( self.filter == "all" ) then return true end

    return GROUPS[flag.kind] == self.filter
end

function PANEL:MatchesSearch(flag)
    if ( self.search == "" ) then return true end

    return string.find(string.lower(flag.steamID64 .. " " .. flag.reason .. " " .. flag.kind), self.search, 1, true) != nil
end

--- Docks one flag row: the account's avatar and id, what the rule concluded, and the detection tag.
---@realm client
---@param flag table
---@return Panel row
function PANEL:BuildRow(flag)
    local secondary = flag.reason .. "  ·  " .. kit.RelativeTime(flag.raisedAt)
    if ( flag.bExempt ) then
        secondary = secondary .. "  ·  " .. marauth.language:Get("anticheat.row.exempt")
    end

    return self:AddRow(flag.steamID64, secondary, {
        steamID64 = flag.steamID64,
        tag = anticheat:GetFlagTitle(flag.kind),
        tagAccent = anticheat:GetFlagAccent(flag),
        tip = anticheat:GetFlagTitle(flag.kind),
        tipBody = anticheat:DescribeFlag(flag),
    })
end

function PANEL:BuildDetail(page, flag)
    anticheat:BuildFlagDetail(page, flag)
end

function PANEL:GetEmptyText()
    if ( !anticheat.bReady ) then
        return marauth.language:Get("anticheat.loading.title"), marauth.language:Get("anticheat.loading.body")
    end

    if ( self.search != "" ) then
        return marauth.language:Get("anticheat.nomatches.title"), marauth.language:Get("anticheat.nomatches.body")
    end

    return marauth.language:Get("anticheat.empty.title"), marauth.language:Get(EMPTIES[self.filter] or EMPTIES.all)
end

--- Rewrites the enforcement state, the open flag count and the switch's label.
---@realm client
function PANEL:RefreshStatus()
    local bEnforce = anticheat.bEnforce
    local count = #( anticheat.flags or {} )
    local meta, metaColor = marauth.language:Get("anticheat.loading.meta"), MARAUTH_COLOR_WARNING

    if ( anticheat.bReady ) then
        meta = marauth.language:GetPlural("anticheat.count.flag", count)
        metaColor = nil
    end

    self.status:SetInfo(bEnforce and marauth.language:Get("anticheat.status.enforcing") or marauth.language:Get("anticheat.status.observing"), bEnforce and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_WARNING, bEnforce and marauth.language:Get("anticheat.status.enforcing.body") or marauth.language:Get("anticheat.status.observing.body"), meta, metaColor)
    self.status:SetPulse(!anticheat.bReady)

    if ( !IsValid(self.toggleButton) ) then return end

    self.toggleButton:SetAction(bEnforce and marauth.language:Get("anticheat.action.stop") or marauth.language:Get("anticheat.action.start"), bEnforce and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_SUCCESS)
    kit.Tip(self.toggleButton, bEnforce and marauth.language:Get("anticheat.action.stop") or marauth.language:Get("anticheat.action.start"), bEnforce and marauth.language:Get("anticheat.toggle.stop.tip") or marauth.language:Get("anticheat.toggle.start.tip"))
    self.actions:InvalidateLayout()
end

function PANEL:GetCount()
    if ( !anticheat.bReady ) then return nil end

    return #( anticheat.flags or {} )
end

--- Raises the dialog that vouches for two accounts sharing a machine.
---@realm client
function PANEL:OpenLinkDialog()
    local modal = kit.Modal(marauth.language:Get("anticheat.action.link"), ScreenScale(200), ScreenScale(136))

    local first = kit.Field(modal, marauth.language:Get("anticheat.link.first.label"), "76561198000000000", marauth.language:Get("anticheat.link.first.hint"))
    local second = kit.Field(modal, marauth.language:Get("anticheat.link.second.label"), "76561198000000001", marauth.language:Get("anticheat.link.second.hint"))
    local reason = kit.Field(modal, marauth.language:Get("anticheat.link.reason.label"), marauth.language:Get("anticheat.link.reason.example"), marauth.language:Get("anticheat.link.reason.hint"))

    local confirm = kit.Action(modal, marauth.language:Get("anticheat.link.confirm"), function()
        net.Start("marauth.anticheat.link")
            net.WriteString(first:GetValue())
            net.WriteString(second:GetValue())
            net.WriteString(reason:GetValue())
        net.SendToServer()

        modal:Close()
    end, { accent = MARAUTH_COLOR_SUCCESS, bPrimary = true })

    confirm:Dock(BOTTOM)
    confirm:DockMargin(0, ScreenScale(3), 0, 0)
    confirm:SetTall(ScreenScale(12))

    first:RequestFocus()
end

vgui.Register("marauth.admin.section.anticheat", PANEL, "marauth.admin.listview")
