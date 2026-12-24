--- How one flag reads: who was flagged, what fired, and the evidence behind it. The evidence is the point of the Anti-Cheat section. A flag nobody can adjudicate is worse than no flag, because it invites a ban nobody can justify, so every flag says what the rule actually saw, not just what it concluded.
---@realm client

if ( !istable(marauth.admin) or !isfunction(marauth.admin.RegisterSection) ) then return end

local anticheat = marauth.anticheat
local kit = marauth.kit

--- Accent per flag kind. Evasion reads red because it is the only group that carries a ban by default; the rest are shades of "worth a look".
local ACCENTS = {
    [MARAUTH_ANTICHEAT_FLAG_EVASION]     = MARAUTH_COLOR_ERROR,
    [MARAUTH_ANTICHEAT_FLAG_ALT]         = MARAUTH_COLOR_ERROR,
    [MARAUTH_ANTICHEAT_FLAG_FAMILYSHARE] = MARAUTH_COLOR_ERROR,
    [MARAUTH_ANTICHEAT_FLAG_VPN]         = MARAUTH_COLOR_WARNING,
    [MARAUTH_ANTICHEAT_FLAG_WIPE]        = MARAUTH_COLOR_INFO,
    [MARAUTH_ANTICHEAT_FLAG_FORGED]      = MARAUTH_COLOR_INFO,
    [MARAUTH_ANTICHEAT_FLAG_SILENT]      = MARAUTH_COLOR_INFO,
    [MARAUTH_ANTICHEAT_FLAG_PROFILE]     = MARAUTH_COLOR_GRAY_LIGHT,
}

--- The colour a flag kind is drawn in.
---@realm client
---@param flag table
---@return Color accent
function anticheat:GetFlagAccent(flag)
    return ACCENTS[flag.kind] or MARAUTH_COLOR_WHITE
end

--- Renders the evidence stored with a flag into one readable line, picking out the fields that matter per kind rather than dumping the table.
---@realm client
---@param flag table
---@return string line
function anticheat:DescribeEvidence(flag)
    local data = istable(flag.data) and flag.data or {}

    if ( flag.kind == MARAUTH_ANTICHEAT_FLAG_VPN or ( flag.kind == MARAUTH_ANTICHEAT_FLAG_EVASION and data.ip ) ) then
        local parts = { data.ip or marauth.language:Get("anticheat.evidence.unknownaddress") }
        if ( isstring(data.provider) and data.provider != "" ) then parts[#parts + 1] = data.provider end
        if ( isstring(data.type) and data.type != "" ) then parts[#parts + 1] = data.type end
        if ( isstring(data.country) and data.country != "" ) then parts[#parts + 1] = string.upper(data.country) end
        if ( data.strikes ) then parts[#parts + 1] = marauth.language:GetPlural("anticheat.count.proxy", data.strikes) end

        return table.concat(parts, "  ·  ")
    end

    if ( data.similarity ) then
        return marauth.language:Get("anticheat.evidence.similarity", data.similarity, marauth.language:GetPlural("anticheat.count.banned", #( data.matches or {} )))
    end

    if ( istable(data.machineAccounts) and #data.machineAccounts > 0 ) then
        return marauth.language:Get("anticheat.evidence.machine", table.concat(data.machineAccounts, ", "))
    end

    if ( data.ownerID64 ) then
        return marauth.language:Get("anticheat.evidence.licence", data.ownerID64)
    end

    if ( istable(data.signals) and #data.signals > 0 ) then
        return marauth.language:Get("anticheat.evidence.signals", table.concat(data.signals, ", "))
    end

    if ( data.knownDevices ) then
        return marauth.language:GetPlural("anticheat.count.device", data.knownDevices)
    end

    return marauth.language:Get("anticheat.evidence.none")
end

--- The one-paragraph summary a flag row shows as its tooltip.
---@realm client
---@param flag table
---@return string summary
function anticheat:DescribeFlag(flag)
    return marauth.language:Get("anticheat.flag.summary", flag.steamID64, flag.reason, self:DescribeEvidence(flag))
end

--- Fills a page with one flag's full record and what can be done about it: excusing the account outright, or dismissing the flag without excusing anything.
---@realm client
---@param page Panel A `marauth.kit.page`.
---@param flag table
function anticheat:BuildFlagDetail(page, flag)
    local accent = self:GetFlagAccent(flag)
    local label = self:GetFlagTitle(flag.kind)

    local identity = page:Add("marauth.admin.identity")
    identity:Dock(TOP)
    identity:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    identity:SetInfo(flag.steamID64, label, flag.steamID64)
    identity:SetTag(label, accent)
    kit.Stamp(page, identity)

    local actions = page:Actions()
    local client = IsValid(marauth.client) and marauth.client or LocalPlayer()

    if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_MANAGE) ) then
        kit.Action(actions, flag.bExempt and marauth.language:Get("anticheat.action.unexempt") or marauth.language:Get("anticheat.action.exempt"), function()
            net.Start("marauth.anticheat.exempt")
                net.WriteString(flag.steamID64)
                net.WriteBool(!flag.bExempt)
            net.SendToServer()
        end, {
            accent = flag.bExempt and MARAUTH_COLOR_WARNING or MARAUTH_COLOR_SUCCESS,
            tip = flag.bExempt and marauth.language:Get("anticheat.action.unexempt.tip") or marauth.language:Get("anticheat.action.exempt.tip"),
            tipBody = flag.bExempt and marauth.language:Get("anticheat.action.unexempt.body") or marauth.language:Get("anticheat.action.exempt.body"),
        })

        kit.Action(actions, marauth.language:Get("anticheat.action.dismiss"), function()
            net.Start("marauth.anticheat.dismiss")
                net.WriteString(flag.steamID64)
                net.WriteString(flag.kind)
            net.SendToServer()
        end, { tip = marauth.language:Get("anticheat.action.dismiss"), tipBody = marauth.language:Get("anticheat.action.dismiss.body") })
    end

    kit.Action(actions, marauth.language:Get("anticheat.action.profile"), function()
        gui.OpenURL("https://steamcommunity.com/profiles/" .. flag.steamID64)
    end, { tip = marauth.language:Get("anticheat.action.profile"), tipBody = marauth.language:Get("anticheat.action.profile.body") })

    kit.Action(actions, marauth.language:Get("anticheat.action.copy"), function()
        SetClipboardText(flag.steamID64)
        marauth.notifications:Add(marauth.language:Get("anticheat.copied", flag.steamID64), 4, MARAUTH_TYPE_SUCCESS)
    end, { tip = marauth.language:Get("anticheat.action.copy"), tipBody = marauth.language:Get("anticheat.action.copy.body") })

    page:Section(marauth.language:Get("anticheat.record.flag"))
    page:Detail(marauth.language:Get("anticheat.record.detection"), label, accent)
    page:Detail(marauth.language:Get("anticheat.record.raised"), os.date("%Y-%m-%d %H:%M", flag.raisedAt) .. "  ·  " .. kit.RelativeTime(flag.raisedAt))
    page:Detail(marauth.language:Get("anticheat.record.machine"), flag.bSharedMachine and marauth.language:Get("anticheat.record.machine.shared") or marauth.language:Get("anticheat.record.machine.notshared"))
    page:Detail(marauth.language:Get("anticheat.record.exempt"), flag.bExempt and marauth.language:Get("anticheat.record.exempt.yes") or marauth.language:Get("anticheat.record.exempt.no"), flag.bExempt and MARAUTH_COLOR_SUCCESS or nil)

    page:Section(marauth.language:Get("anticheat.record.reason"))
    page:Body(flag.reason, MARAUTH_COLOR_WHITE_70)

    page:Section(marauth.language:Get("anticheat.record.evidence"))
    page:Body(self:DescribeEvidence(flag), MARAUTH_COLOR_WHITE_70)
end
