--- How one ban reads: its kind and colour, its deadline phrase, its tooltip, and the full record the Bans section's detail pane shows, with the account's earlier bans beneath it when there is an account behind it.
---@realm client

local ban = marauth.ban
local kit = marauth.kit

--- What each ban kind is called and the accent it carries. Address bans read cooler than account bans because they are the blunter instrument.
local KINDS = {
    [MARAUTH_BAN_KIND_STEAMID] = { label = "admin.panel.bans.kind.account", color = MARAUTH_COLOR_ERROR },
    [MARAUTH_BAN_KIND_DEVICE]  = { label = "admin.panel.bans.kind.device",  color = MARAUTH_COLOR_WARNING },
    [MARAUTH_BAN_KIND_IP]      = { label = "admin.panel.bans.kind.address", color = MARAUTH_COLOR_INFO },
}

--- The ban's kind label and its colour.
---@realm client
---@param entry table Ban row.
---@return string label
---@return Color accent
function ban:GetKindStyle(entry)
    local kind = KINDS[entry.kind] or KINDS[MARAUTH_BAN_KIND_STEAMID]

    return marauth.language:Get(kind.label), kind.color
end

--- The name a ban is listed under: the stored name, else the target itself.
---@realm client
---@param entry table Ban row.
---@return string headline
function ban:GetHeadline(entry)
    return isstring(entry.name) and entry.name != "" and entry.name or entry.target
end

--- The deadline phrase. A permanent ban says so, and a live one counts down rather than printing a date nobody has to read.
---@realm client
---@param entry table Ban row.
---@return string phrase
function ban:DescribeDeadline(entry)
    local expires = tonumber(entry.expires) or 0
    if ( expires <= 0 ) then
        return marauth.language:Get("admin.panel.access.deadline.permanent")
    end

    local remaining = expires - os.time()
    if ( remaining <= 0 ) then
        return marauth.language:Get("admin.panel.access.deadline.lapsed", marauth.util:FormatDuration(-remaining))
    end

    return marauth.language:Get("admin.panel.access.deadline.expires", marauth.util:FormatDuration(remaining))
end

--- The ban's reason, or a placeholder saying there is none.
---@realm client
---@param entry table Ban row.
---@return string note
function ban:GetNote(entry)
    return isstring(entry.reason) and entry.reason != "" and entry.reason or marauth.language:Get("admin.panel.access.note.none")
end

--- The ban list row's second line: the deadline, then the reason.
---@realm client
---@param entry table Ban row.
---@return string line
function ban:DescribeLine(entry)
    return marauth.language:Get("admin.panel.pair", self:DescribeDeadline(entry), self:GetNote(entry))
end

--- The one-paragraph summary a ban row shows as its tooltip.
---@realm client
---@param entry table Ban row.
---@return string summary
function ban:DescribeEntry(entry)
    return marauth.language:Get("admin.panel.bans.summary", entry.target, self:DescribeDeadline(entry), self:GetStaffName(entry), os.date("%Y-%m-%d %H:%M", entry.bannedAt), entry.source, self:GetNote(entry))
end

--- What became of a ban on an account's record: lifted, lapsed, or still standing.
---@realm client
---@param entry table Ban row from the history.
---@return string outcome
---@return Color accent
local function describeOutcome(entry)
    if ( ( tonumber(entry.removedAt) or 0 ) > 0 ) then
        return marauth.language:Get("admin.panel.bans.outcome.lifted", kit.RelativeTime(entry.removedAt)), MARAUTH_COLOR_WHITE_40
    end

    if ( !ban:IsEntryActive(entry) ) then
        return marauth.language:Get("admin.panel.bans.outcome.lapsed"), MARAUTH_COLOR_WHITE_40
    end

    return marauth.language:Get("admin.panel.bans.outcome.active"), MARAUTH_COLOR_ERROR
end

--- Docks the account's earlier bans, or a line saying they are on the way. The history is fetched when a ban is opened and arrives through `OnBanHistoryUpdated`.
---@realm client
---@param page Panel
---@param entry table Ban row.
local function buildHistory(page, entry)
    local history = ban.history[entry.steamID64]

    page:Section(marauth.language:Get("admin.panel.bans.history.title"), { trailing = istable(history) and marauth.language:GetPlural("admin.panel.bans.count", #history) or nil })

    if ( !istable(history) ) then
        page:Body(marauth.language:Get("admin.panel.bans.history.fetching"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        return
    end

    if ( #history == 0 ) then
        page:Body(marauth.language:Get("admin.panel.bans.history.none"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        return
    end

    for i = 1, #history do
        local past = history[i]
        local outcome, accent = describeOutcome(past)

        local row = page:Row(ban:GetNote(past), marauth.language:Get("admin.panel.bans.history.line", os.date("%Y-%m-%d", past.bannedAt), ban:GetStaffName(past), past.source))
        local tag = row:AddTrailing(vgui.Create("marauth.kit.tag"))
        tag:SetTag(outcome, accent)
        kit.Tip(row, ban:GetNote(past), ban:DescribeEntry(past))
    end
end

--- Fills a page with one ban's full record and the ways out of it. Lifting asks first: a misclick puts a banned account straight back on the server, and nobody notices until they are already in.
---@realm client
---@param page Panel A `marauth.kit.page`.
---@param entry table Ban row.
function ban:BuildEntryDetail(page, entry)
    local kindLabel, accent = self:GetKindStyle(entry)
    local bAccount = marauth.util:IsSteamID64(entry.steamID64)

    local identity = page:Add("marauth.admin.identity")
    identity:Dock(TOP)
    identity:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    identity:SetInfo(self:GetHeadline(entry), entry.target, bAccount and entry.steamID64 or nil)
    identity:SetTag(kindLabel, accent)
    kit.Stamp(page, identity)

    local actions = page:Actions()
    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_BAN_REMOVE) ) then
        kit.Action(actions, marauth.language:Get("admin.panel.bans.action.lift"), function()
            ban:ConfirmRemove(entry)
        end, { accent = MARAUTH_COLOR_SUCCESS, tip = marauth.language:Get("admin.panel.bans.action.lift.tip"), tipBody = marauth.language:Get("admin.panel.bans.action.lift.body") })
    end

    kit.Action(actions, marauth.language:Get("admin.panel.bans.action.copy"), function()
        SetClipboardText(entry.target)
        marauth.notifications:Add(marauth.language:Get("admin.panel.access.copied", entry.target), 4, MARAUTH_TYPE_SUCCESS)
    end, { tip = marauth.language:Get("admin.panel.bans.action.copy"), tipBody = marauth.language:Get("admin.panel.bans.action.copy.body") })

    if ( bAccount ) then
        kit.Action(actions, marauth.language:Get("admin.panel.access.action.profile"), function()
            gui.OpenURL("https://steamcommunity.com/profiles/" .. entry.steamID64)
        end, { tip = marauth.language:Get("admin.panel.access.action.profile"), tipBody = marauth.language:Get("admin.panel.access.action.profile.body") })
    end

    page:Section(marauth.language:Get("admin.panel.access.section.record"))
    page:Detail(marauth.language:Get("admin.panel.access.detail.kind"), kindLabel, accent)
    page:Detail(marauth.language:Get("admin.panel.bans.detail.target"), entry.target)
    page:Detail(marauth.language:Get("admin.panel.bans.detail.banned"), marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M", entry.bannedAt), kit.RelativeTime(entry.bannedAt)))
    page:Detail(marauth.language:Get("admin.panel.access.detail.by"), self:GetStaffName(entry))
    page:Detail(marauth.language:Get("admin.panel.bans.detail.source"), entry.source)
    page:Detail(marauth.language:Get("admin.panel.access.detail.expires"), ( tonumber(entry.expires) or 0 ) <= 0 and marauth.language:Get("admin.panel.access.expiry.never") or marauth.language:Get("admin.panel.pair", self:FormatExpiry(entry), self:DescribeDeadline(entry)))

    page:Section(marauth.language:Get("admin.panel.access.section.reason"))
    page:Body(self:GetNote(entry), MARAUTH_COLOR_WHITE_70)

    if ( !bAccount ) then return end

    buildHistory(page, entry)
end
