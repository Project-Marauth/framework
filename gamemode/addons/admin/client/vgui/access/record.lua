--- How one roster entry reads: its state, its deadline phrase, its tooltip, and the full record the Access section's detail pane and the entry dialog both show. Kept apart from the section panel because the record is drawn in two places, and the two must never disagree about what an entry means.
---@realm client

local access = marauth.admin.access
local kit = marauth.kit

--- The entry's state word and its colour: a live deny in red, a live pass in green, anything lapsed in grey.
---@realm client
---@param entry table Roster entry.
---@return string label
---@return Color accent
function access:GetEntryState(entry)
    if ( !self:IsEntryActive(entry) ) then
        return marauth.language:Get("admin.panel.access.state.expired"), MARAUTH_COLOR_WHITE_40
    end

    if ( entry.type == MARAUTH_ACCESS_TYPE_DENY ) then
        return marauth.language:Get("admin.panel.access.state.deny"), MARAUTH_COLOR_ERROR
    end

    return marauth.language:Get("admin.panel.access.state.allow"), MARAUTH_COLOR_SUCCESS
end

--- The deadline phrase. A permanent entry says so, a live one counts down, and a lapsed one says how long ago it fell over rather than printing a date nobody has to read.
---@realm client
---@param entry table Roster entry.
---@return string phrase
function access:DescribeDeadline(entry)
    if ( self:IsPlaytesterEntry(entry) ) then
        return marauth.language:Get("admin.panel.access.deadline.playtester")
    end

    local expires = tonumber(entry.expires) or 0
    if ( expires <= 0 ) then
        return marauth.language:Get("admin.panel.access.deadline.permanent")
    end

    local remaining = expires - os.time()
    if ( remaining <= 0 ) then
        return marauth.language:Get("admin.panel.access.deadline.lapsed", self:FormatDuration(-remaining))
    end

    return marauth.language:Get("admin.panel.access.deadline.expires", self:FormatDuration(remaining))
end

--- The entry's note, or a placeholder saying there is none.
---@realm client
---@param entry table Roster entry.
---@return string note
function access:GetEntryNote(entry)
    return isstring(entry.reason) and entry.reason != "" and entry.reason or marauth.language:Get("admin.panel.access.note.none")
end

--- The roster row's second line: the deadline, then the note or, without one, the id.
---@realm client
---@param entry table Roster entry.
---@return string line
function access:DescribeEntryLine(entry)
    local note = isstring(entry.reason) and entry.reason != "" and entry.reason or entry.steamID64

    return marauth.language:Get("admin.panel.pair", self:DescribeDeadline(entry), note)
end

--- The one-paragraph summary a roster row shows as its tooltip.
---@realm client
---@param entry table Roster entry.
---@return string summary
function access:DescribeEntry(entry)
    local verdict = "@admin.panel.access.verdict.lapsed"
    if ( self:IsEntryActive(entry) ) then
        verdict = entry.type == MARAUTH_ACCESS_TYPE_DENY and "@admin.panel.access.verdict.deny" or "@admin.panel.access.verdict.allow"
    end

    return marauth.language:Get("admin.panel.access.summary", entry.steamID64, verdict, self:DescribeDeadline(entry), self:GetStaffName(entry), os.date("%Y-%m-%d %H:%M", entry.addedAt), self:GetEntryNote(entry))
end

--- The expiry line of the full record: never, the date with what is left of it, or the playtester rule.
---@realm client
---@param entry table Roster entry.
---@return string expiry
local function describeExpiry(entry)
    if ( access:IsPlaytesterEntry(entry) ) then
        return marauth.language:Get("admin.panel.access.expiry.playtester")
    end

    if ( ( tonumber(entry.expires) or 0 ) <= 0 ) then
        return marauth.language:Get("admin.panel.access.expiry.never")
    end

    local formatted = access:FormatExpiry(entry)

    if ( !access:IsEntryActive(entry) ) then
        return formatted
    end

    return marauth.language:Get("admin.panel.access.expiry.remaining", formatted, access:FormatDuration(entry.expires - os.time()))
end

--- Fills a page with one entry's full record and the ways out of it: flipping it between pass and block, editing it, removing it, the profile in the Steam overlay and the id on the clipboard. Both destructive actions confirm first.
---@realm client
---@param page Panel A `marauth.kit.page`.
---@param entry table Roster entry.
---@param onLeave? fun() Runs before an action that opens another dialog, so a hosting dialog can close itself.
function access:BuildEntryDetail(page, entry, onLeave)
    local bDeny = entry.type == MARAUTH_ACCESS_TYPE_DENY
    local bPlaytester = self:IsPlaytesterEntry(entry)
    local state, accent = self:GetEntryState(entry)
    local flipKey = bDeny and "admin.panel.access.state.allow" or "admin.panel.access.state.deny"

    local function leave()
        if ( isfunction(onLeave) ) then onLeave() end
    end

    local identity = page:Add("marauth.admin.identity")
    identity:Dock(TOP)
    identity:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    identity:SetInfo(self:GetDisplayName(entry), entry.steamID64, entry.steamID64)
    identity:SetTag(state, accent)
    kit.Stamp(page, identity)

    self:ResolveName(entry.steamID64, function(name)
        if ( IsValid(identity) ) then
            identity:SetTitle(name)
        end
    end)

    local actions = page:Actions()

    kit.Action(actions, marauth.language:Get(flipKey), function()
        leave()
        access:ConfirmFlip(entry)
    end, {
        accent = bDeny and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR,
        tip = marauth.language:Get(flipKey),
        tipBody = marauth.language:Get(bDeny and "admin.panel.access.flip.allow.body" or "admin.panel.access.flip.deny.body"),
    })

    if ( !bPlaytester ) then
        kit.Action(actions, marauth.language:Get("admin.panel.access.action.edit"), function()
            leave()
            access:OpenAddDialog(entry)
        end, { tip = marauth.language:Get("admin.panel.access.action.edit"), tipBody = marauth.language:Get("admin.panel.access.action.edit.body") })
    end

    kit.Action(actions, marauth.language:Get("admin.panel.access.action.profile"), function()
        gui.OpenURL("https://steamcommunity.com/profiles/" .. entry.steamID64)
    end, { tip = marauth.language:Get("admin.panel.access.action.profile"), tipBody = marauth.language:Get("admin.panel.access.action.profile.body") })

    kit.Action(actions, marauth.language:Get("admin.panel.access.action.copy"), function()
        SetClipboardText(entry.steamID64)
        marauth.notifications:Add(marauth.language:Get("admin.panel.access.copied", entry.steamID64), 4, MARAUTH_TYPE_SUCCESS)
    end, { tip = marauth.language:Get("admin.panel.access.action.copy"), tipBody = marauth.language:Get("admin.panel.access.action.copy.body") })

    if ( !bPlaytester ) then
        kit.Action(actions, marauth.language:Get("admin.panel.access.action.remove"), function()
            leave()
            access:ConfirmRemove(entry)
        end, { accent = MARAUTH_COLOR_ERROR, tip = marauth.language:Get("admin.panel.access.action.remove"), tipBody = marauth.language:Get("admin.panel.access.action.remove.body") })
    end

    page:Section(marauth.language:Get("admin.panel.access.section.record"))
    local kindWord = marauth.language:Get(bDeny and "admin.panel.access.state.deny" or "admin.panel.access.state.allow")
    local kind = self:IsEntryActive(entry) and kindWord or marauth.language:Get("admin.panel.access.kind.lapsed", kindWord)
    page:Detail(marauth.language:Get("admin.panel.access.detail.kind"), kind, accent)
    page:Detail(marauth.language:Get("admin.panel.access.detail.added"), marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d %H:%M", entry.addedAt), kit.RelativeTime(entry.addedAt)))
    page:Detail(marauth.language:Get("admin.panel.access.detail.by"), self:GetStaffName(entry))
    page:Detail(marauth.language:Get("admin.panel.access.detail.expires"), describeExpiry(entry))

    page:Section(marauth.language:Get("admin.panel.access.section.reason"))
    page:Body(self:GetEntryNote(entry), MARAUTH_COLOR_WHITE_70)

    if ( !bPlaytester ) then return end

    page:Body(marauth.language:Get("admin.panel.access.playtester.body"), MARAUTH_COLOR_WHITE_50)
end
