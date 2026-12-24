--- One person's profile as the Records section shows it: who they are, the actions open to the staff member reading it, what they are under right now, their account and characters here and their identity on the website, and every record held on them.
---@realm client

local moderation = marauth.admin.moderation
local kit = marauth.kit

--- Record filters across the top of the record list. `id` doubles as the predicate key in `RECORD_FILTERS`.
local RECORD_CHIPS = {
    { id = "all",          name = "@admin.panel.moderation.chip.all.name",          description = "@admin.panel.moderation.chip.all.description" },
    { id = "restrictions", name = "@admin.panel.moderation.chip.restrictions.name", description = "@admin.panel.moderation.chip.restrictions.description" },
    { id = "warnings",     name = "@admin.panel.moderation.chip.warnings.name",     description = "@admin.panel.moderation.chip.warnings.description" },
    { id = "notes",        name = "@admin.panel.moderation.chip.notes.name",        description = "@admin.panel.moderation.chip.notes.description" },
}

local RECORD_FILTERS = {
    all = function() return true end,
    restrictions = function(record) return moderation:IsRestriction(record.kind) end,
    warnings = function(record) return record.kind == MARAUTH_MODERATION_KIND_WARN or record.kind == MARAUTH_MODERATION_KIND_KICK end,
    notes = function(record) return record.kind == MARAUTH_MODERATION_KIND_NOTE end,
}

--- Why the website's side of a profile is missing, by the code its request failed with.
local PLATFORM_FAILURES = {
    offline = "admin.panel.moderation.platform.offline",
    timeout = "admin.panel.moderation.platform.timeout",
    forbidden = "admin.panel.moderation.platform.forbidden",
    no_access = "admin.panel.moderation.platform.noaccess",
    busy = "admin.panel.moderation.platform.busy",
}

--- A unix time as a date and a relative age.
---@realm client
---@param time number
---@return string label
local function formatWhen(time)
    time = tonumber(time) or 0
    if ( time <= 0 ) then return marauth.language:Get("admin.panel.moderation.unknown") end

    return marauth.language:Get("admin.panel.pair", os.date("%Y-%m-%d", time), kit.RelativeTime(time))
end

--- A usergroup's display name and colour.
---@realm client
---@param uniqueID string
---@return string name
---@return Color color
local function groupStyle(uniqueID)
    local group = istable(marauth.usergroup) and marauth.usergroup:Get(uniqueID) or nil
    if ( !istable(group) ) then return tostring(uniqueID or "user"), MARAUTH_COLOR_WHITE end

    return isstring(group.name) and marauth.language:Translate(group.name) or uniqueID, group:GetColor()
end

--- The most severe restriction a person is under, as a tag, or whether they are online.
---@realm client
---@param steamID64 string
---@return string|nil tag
---@return Color|nil accent
function moderation:GetStandingTag(steamID64)
    local standing = self:GetStanding(steamID64)

    for _, kind in ipairs({ MARAUTH_MODERATION_KIND_BAN, MARAUTH_MODERATION_KIND_MUTE, MARAUTH_MODERATION_KIND_GAG, MARAUTH_MODERATION_KIND_OOC }) do
        if ( standing[kind] != nil ) then
            local def = self:GetKind(kind)

            return marauth.language:Translate(def.tag), def.color
        end
    end

    if ( IsValid(player.GetBySteamID64(steamID64)) ) then
        return marauth.language:Get("admin.panel.moderation.standing.online"), MARAUTH_COLOR_SUCCESS
    end

    return nil, nil
end

--- Docks the name, ids and standing at the top of a profile.
---@realm client
---@param page Panel
---@param person table
---@param name string
function moderation:BuildProfileHeader(page, person, name)
    local identity = page:Add("marauth.admin.identity")
    identity:Dock(TOP)
    identity:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    identity:SetInfo(name, marauth.language:Get("admin.panel.pair", util.SteamIDFrom64(person.steamID64) or "", person.steamID64), person.steamID64)

    local tag, accent = self:GetStandingTag(person.steamID64)
    identity:SetTag(tag or marauth.language:Get("admin.panel.moderation.standing.offline"), accent or MARAUTH_COLOR_WHITE_40)

    kit.Stamp(page, identity)
end

--- Docks the sanctions the staff member may issue, then the tools that only read or move: copying the id, the Steam and website profiles, and going to or bringing somebody online.
---@realm client
---@param page Panel
---@param person table
---@param platform? table
function moderation:BuildProfileActions(page, person, platform)
    local client = self:GetLocalPlayer()
    local online = player.GetBySteamID64(person.steamID64)
    local bSelf = IsValid(client) and client:SteamID64() == person.steamID64

    if ( !bSelf ) then
        local actions = page:Actions()

        for _, item in ipairs(self:GetKinds()) do
            if ( !self:CanIssue(client, item.id) ) then continue end

            local bOffline = item.def.bNeedsOnline and !IsValid(online)

            kit.Action(actions, marauth.language:Translate(item.def.name), function()
                moderation:OpenIssueDialog(person, item.id)
            end, {
                accent = item.def.color,
                bLocked = bOffline,
                tip = marauth.language:Translate(item.def.name),
                tipBody = bOffline and marauth.language:Get("admin.panel.moderation.offline.body") or marauth.language:Translate(item.def.description),
            })
        end

        if ( #actions:GetChildren() == 0 ) then
            actions:Remove()
        end
    end

    local tools = page:Actions()

    kit.Action(tools, marauth.language:Get("admin.panel.moderation.action.copy"), function()
        SetClipboardText(person.steamID64)
        marauth.notifications:Add(marauth.language:Get("admin.panel.access.copied", person.steamID64), 4, MARAUTH_TYPE_SUCCESS)
    end, { tip = marauth.language:Get("admin.panel.moderation.action.copy"), tipBody = marauth.language:Get("admin.panel.moderation.action.copy.body") })

    kit.Action(tools, marauth.language:Get("admin.panel.moderation.action.steam"), function()
        gui.OpenURL("https://steamcommunity.com/profiles/" .. person.steamID64)
    end, { tip = marauth.language:Get("admin.panel.moderation.action.steam.tip"), tipBody = marauth.language:Get("admin.panel.moderation.action.steam.body") })

    if ( istable(platform) and isstring(platform.dossierUrl) and platform.dossierUrl != "" ) then
        kit.Action(tools, marauth.language:Get("admin.panel.moderation.action.site"), function()
            gui.OpenURL(platform.dossierUrl)
        end, { tip = marauth.language:Get("admin.panel.moderation.action.site"), tipBody = marauth.language:Get("admin.panel.moderation.action.site.body") })
    end

    if ( !IsValid(online) or bSelf ) then return end

    for _, tool in ipairs({ { command = "goto", label = "admin.panel.moderation.tool.goto", body = "admin.panel.moderation.tool.goto.body" }, { command = "bring", label = "admin.panel.moderation.tool.bring", body = "admin.panel.moderation.tool.bring.body" } }) do
        local def = marauth.command.registry[tool.command]
        if ( !istable(def) or !marauth.command:HasAccess(client, def) ) then continue end

        kit.Action(tools, marauth.language:Get(tool.label), function()
            marauth.command:Send("/" .. tool.command .. " \"" .. person.steamID64 .. "\"")
        end, { tip = marauth.language:Get(tool.label), tipBody = marauth.language:Get(tool.body) })
    end
end

--- Docks what a person is under right now, each with how long it has left and a way to lift it.
---@realm client
---@param page Panel
---@param person table
---@param records table Merged records.
function moderation:BuildProfileStanding(page, person, records)
    local client = self:GetLocalPlayer()
    local standing = self:GetStanding(person.steamID64)
    local count = table.Count(standing)

    page:Section(marauth.language:Get("admin.panel.moderation.standing.title"), { trailing = count > 0 and marauth.language:Get("admin.panel.moderation.standing.count", count) or nil })

    if ( count == 0 ) then
        page:Body(marauth.language:Get("admin.panel.moderation.standing.none"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
        return
    end

    for _, item in ipairs(self:GetKinds()) do
        local expires = standing[item.id]
        if ( expires == nil ) then continue end

        local source = nil
        for i = 1, #records do
            if ( records[i].kind == item.id and records[i].status == MARAUTH_MODERATION_STATUS_ACTIVE ) then
                source = records[i]
                break
            end
        end

        local remaining = self:DescribeRemaining({ kind = item.id, expires = expires, removedAt = 0 })
        local secondary = remaining

        if ( source ) then
            local issuedBy = tostring(source.issuedByName or marauth.language:Get("admin.panel.moderation.unknown"))

            if ( isstring(source.reason) and source.reason != "" ) then
                secondary = marauth.language:Get("admin.panel.moderation.standing.line.reason", remaining, issuedBy, source.reason)
            else
                secondary = marauth.language:Get("admin.panel.pair", remaining, issuedBy)
            end
        end

        local row = page:Row(marauth.language:Translate(item.def.standing or item.def.tag), secondary, { accent = item.def.color })

        if ( self:CanLift(client, item.id) ) then
            row:AddTrailing(kit.Action(row, marauth.language:Get("admin.panel.moderation.action.lift"), function()
                moderation:OpenLiftDialog(person, item.id)
            end, { accent = MARAUTH_COLOR_SUCCESS, tip = marauth.language:Get("admin.panel.moderation.action.lift"), tipBody = marauth.language:Get("admin.panel.moderation.standing.lift.body") }))
        end

        if ( source ) then
            row:SetClickable(true)

            row.DoClick = function()
                moderation:OpenRecordDialog(person, source, moderation:GetPlatformData(person.steamID64))
            end
        end
    end
end

--- Docks a person's account and characters on this server and their identity on the website.
---@realm client
---@param page Panel
---@param person table
---@param data table The profile from this server.
---@param platformState? table The website's side, as it stands.
---@param records table Merged records.
function moderation:BuildProfileDetails(page, person, data, platformState, records)
    local account = istable(data.account) and data.account or nil
    local online = istable(data.online) and data.online or nil

    page:Section(marauth.language:Get("admin.panel.moderation.profile.title"))

    page:Detail(marauth.language:Get("admin.panel.moderation.detail.steamname"), account and account.name != "" and account.name or self:GetPersonName(person))

    if ( online ) then
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.playing"), online.characterName or marauth.language:Get("admin.panel.moderation.character.none"))
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.online"), marauth.language:Get("admin.panel.moderation.online.for", marauth.util:FormatDuration(online.session or 0)))
    elseif ( account ) then
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.lastseen"), formatWhen(account.lastJoin))
    else
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.lastseen"), marauth.language:Get("admin.panel.moderation.lastseen.never"))
    end

    local groupName, groupColor = groupStyle(online and online.userGroup or ( account and account.userGroup ) or MARAUTH_USERGROUP_ID_USER)
    page:Detail(marauth.language:Get("admin.panel.moderation.detail.usergroup"), groupName, groupColor)

    if ( account ) then
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.firstjoined"), formatWhen(account.firstJoin))
    end

    local recorded = platformState and platformState.bOk and platformState.data and platformState.data.playtime or nil
    if ( recorded ) then
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.playtime"), recorded.seconds >= 60 and marauth.language:GetPlural("admin.panel.moderation.playtime.value", recorded.sessions, marauth.util:FormatDuration(recorded.seconds)) or marauth.language:Get("admin.panel.moderation.playtime.short"))
    elseif ( !platformState or platformState.bPending ) then
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.playtime"), marauth.language:Get("admin.panel.moderation.playtime.asking"))
    else
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.playtime"), marauth.language:Get("admin.panel.moderation.playtime.unavailable"))
    end

    local characters = istable(data.characters) and data.characters or {}
    if ( #characters > 0 ) then
        local names = {}
        for i = 1, math.min(#characters, 4) do
            names[i] = marauth.language:Get("admin.panel.moderation.characters.entry", tostring(characters[i].name), marauth.util:FormatDuration(characters[i].playTime))
        end

        local list = table.concat(names, ", ")
        if ( #characters > 4 ) then
            list = marauth.language:Get("admin.panel.moderation.characters.more", list)
        end

        page:Detail(marauth.language:Get("admin.panel.moderation.detail.characters"), marauth.language:Get("admin.panel.pair", #characters, list))
    else
        page:Detail(marauth.language:Get("admin.panel.moderation.detail.characters"), marauth.language:Get("admin.panel.moderation.characters.none"))
    end

    local warnings = 0
    for i = 1, #records do
        if ( records[i].kind == MARAUTH_MODERATION_KIND_WARN and records[i].status == MARAUTH_MODERATION_STATUS_RECORDED ) then
            warnings = warnings + 1
        end
    end

    local platform = platformState and platformState.bOk and platformState.data or nil
    local points = platform and platform.totals and platform.totals.points or 0
    page:Detail(marauth.language:Get("admin.panel.moderation.detail.warnings"), points > 0 and marauth.language:Get("admin.panel.moderation.warnings.points", warnings, points) or tostring(warnings), warnings > 0 and MARAUTH_COLOR_WARNING or nil)

    if ( !platform ) then return end

    local website = platform.person or {}
    page:Detail(marauth.language:Get("admin.panel.moderation.detail.discord"), website.discordName != "" and website.discordName or ( website.discordId != "" and website.discordId or marauth.language:Get("admin.panel.moderation.discord.none") ))
    page:Detail(marauth.language:Get("admin.panel.moderation.detail.website"), website.bLinked and marauth.language:Get("admin.panel.moderation.website.joined", website.role != "" and website.role or marauth.language:Get("admin.panel.moderation.website.member"), formatWhen(website.joinedAt)) or marauth.language:Get("admin.panel.moderation.website.none"))
end

--- The website's side of a person's profile, when it has arrived.
---@realm client
---@param steamID64 string
---@return table|nil platform
function moderation:GetPlatformData(steamID64)
    local profile = self:GetProfile(steamID64)
    local platform = profile and profile.platform

    return platform and platform.bOk and platform.data or nil
end

--- The second line of one record's row: where it stands, when, who, and where from.
---@realm client
---@param record table
---@return string line
function moderation:DescribeRecordLine(record)
    local parts = {}

    if ( self:IsRestriction(record.kind) ) then
        local remaining = record.status == MARAUTH_MODERATION_STATUS_ACTIVE and self:DescribeRemaining(record) or self:GetStatusStyle(record)
        parts[#parts + 1] = remaining
    elseif ( record.status == MARAUTH_MODERATION_STATUS_VOIDED ) then
        parts[#parts + 1] = self:GetStatusStyle(record)
    end

    parts[#parts + 1] = kit.RelativeTime(record.issuedAt)
    parts[#parts + 1] = tostring(record.issuedByName or marauth.language:Get("admin.panel.moderation.unknown"))
    parts[#parts + 1] = self:GetOriginLabel(record)

    return table.concat(parts, "  ·  ")
end

--- Docks every record held on a person, filtered by the chips above them, with a line saying how much of it came from the website.
---@realm client
---@param page Panel
---@param person table
---@param records table Merged records.
---@param platformState? table
---@param view Panel The Records section, which remembers the filter.
function moderation:BuildProfileRecords(page, person, records, platformState, view)
    local filter = IsValid(view) and view.recordFilter or "all"
    local passes = RECORD_FILTERS[filter] or RECORD_FILTERS.all

    page:Section(marauth.language:Get("admin.panel.access.section.record"), { trailing = marauth.language:GetPlural("admin.panel.moderation.records.count", #records) })

    kit.ChoiceRow(page, marauth.admin:TranslateChoices(RECORD_CHIPS), {
        getSelected = function()
            return IsValid(view) and view.recordFilter or "all"
        end,
        setSelected = function(id)
            if ( !IsValid(view) or view.recordFilter == id ) then return end

            view.recordFilter = id
            view:RefreshDetail()
        end,
    })

    if ( !platformState or platformState.bPending ) then
        page:Body(marauth.language:Get("admin.panel.moderation.platform.asking"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
    elseif ( !platformState.bOk ) then
        local failure = PLATFORM_FAILURES[platformState.code]
        if ( failure ) then
            page:Body(marauth.language:Get(failure), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        elseif ( platformState.message != "" ) then
            page:Body(marauth.language:Get("admin.panel.moderation.platform.failed.message", platformState.message), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        else
            page:Body(marauth.language:Get("admin.panel.moderation.platform.failed"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        end
    end

    local platform = platformState and platformState.bOk and platformState.data or nil
    local shown = 0

    for i = 1, #records do
        local record = records[i]
        if ( !passes(record) ) then continue end

        local def = self:GetKind(record.kind)
        if ( !def ) then continue end

        shown = shown + 1

        local bFaded = record.status == MARAUTH_MODERATION_STATUS_VOIDED or record.status == MARAUTH_MODERATION_STATUS_LIFTED or record.status == MARAUTH_MODERATION_STATUS_EXPIRED
        local primary = isstring(record.reason) and record.reason != "" and record.reason or marauth.language:Get("admin.panel.access.note.none")

        local row = page:Row(primary, self:DescribeRecordLine(record), {
            accent = bFaded and MARAUTH_COLOR_WHITE_40 or MARAUTH_COLOR_WHITE,
            onClick = function()
                moderation:OpenRecordDialog(person, record, platform)
            end,
        })

        local tag = row:AddTrailing(vgui.Create("marauth.kit.tag"))
        tag:SetTag(marauth.language:Translate(def.tag), bFaded and MARAUTH_COLOR_WHITE_40 or def.color)

        kit.Tip(row, marauth.language:Translate(def.name), primary)
    end

    if ( shown == 0 ) then
        page:Body(marauth.language:Get(#records == 0 and "admin.panel.moderation.records.empty" or "admin.panel.moderation.records.filtered"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
    end
end

--- Fills a page with one person's whole profile. Safe to rebuild as data arrives: the parts still on their way say so.
---@realm client
---@param page Panel A `marauth.kit.page`.
---@param person table `{ steamID64, name }`.
---@param view? Panel The Records section hosting it.
function moderation:BuildProfileDetail(page, person, view)
    local profile = self:GetProfile(person.steamID64)
    local data = profile and profile.data or nil
    local platformState = profile and profile.platform or nil
    local platform = platformState and platformState.bOk and platformState.data or nil

    local name = self:GetPersonName(person)
    if ( data and data.name != "" ) then
        name = data.name
    elseif ( platform and platform.person and platform.person.name != "" ) then
        name = platform.person.name
    end

    self:BuildProfileHeader(page, person, name)
    self:BuildProfileActions(page, { steamID64 = person.steamID64, name = name }, platform)

    if ( !data ) then
        page:Body(marauth.language:Get("admin.panel.moderation.profile.reading"), MARAUTH_COLOR_WHITE_30, "marauth.kit.small")
        return
    end

    local subject = { steamID64 = person.steamID64, name = name }
    local records = self:GetMergedRecords(person.steamID64)

    self:BuildProfileStanding(page, subject, records)
    self:BuildProfileDetails(page, subject, data, platformState, records)
    self:BuildProfileRecords(page, subject, records, platformState, view)
end
