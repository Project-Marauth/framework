--- Client half of moderation: what the local player is under and why their chat or voice went quiet, the warning dialog, public announcements, and the stores behind the Records section (the directory, a search, and the profiles that have been opened).
---@realm client

local moderation = marauth.admin.moderation
local kit = marauth.kit

--- Seconds a profile is reused before opening it again asks the server afresh.
local PROFILE_FRESH = 20

--- Seconds between two "nobody can hear you" reminders while gagged.
local GAG_REMINDER_INTERVAL = 8

--- Colours of a public announcement after its tag: the player's name, what happened to them, and the reason, each quieter than the last.
local ANNOUNCE_NAME_COLOR   = Color(235, 235, 235)
local ANNOUNCE_BODY_COLOR   = Color(190, 190, 190)
local ANNOUNCE_REASON_COLOR = Color(140, 140, 140)

moderation.self = moderation.self or {}
moderation.directory = moderation.directory or { restricted = {}, recent = {}, bLoaded = false }
moderation.search = moderation.search or { text = "", people = {}, bPending = false }
moderation.profiles = moderation.profiles or {}
moderation.standing = moderation.standing or {}
moderation.warnings = moderation.warnings or {}
moderation.bPlatformAvailable = moderation.bPlatformAvailable == true

--- The local player, preferring the framework's cached handle.
---@realm client
---@return Player|nil client
function moderation:GetLocalPlayer()
    return IsValid(marauth.client) and marauth.client or LocalPlayer()
end

--- The restriction of one kind the local player is under, or nil.
---@realm client
---@param kind string
---@return table|nil restriction `{ expires, reason }`.
function moderation:GetOwnRestriction(kind)
    local restriction = self.self[kind]
    if ( !istable(restriction) ) then return nil end
    if ( !marauth.util:IsDeadlineLive(restriction.expires) ) then return nil end

    return restriction
end

net.Receive("marauth.moderation.state", function()
    local state = net.ReadTable()

    moderation.self = istable(state) and state or {}

    hook.Run("OnModerationStateChanged", moderation.self)
end)

net.Receive("marauth.moderation.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    message = marauth.language:Translate(message)

    if ( isstring(message) and message != "" ) then
        marauth.notifications:Add(message, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
    end

    hook.Run("OnModerationResult", bSuccess == true, message)
end)

--- Prints a public announcement as a tagged chat line, e.g. "(BAN) Bob was banned for 1 day. Reason: mass RDM". Every string goes in as its own plain part, so the chatbox escapes any markup a name or reason carries.
---@realm client
---@param kind string
---@param targetName? string
---@param seconds? number
---@param reason? string
function moderation:ShowAnnouncement(kind, targetName, seconds, reason)
    local def = self:GetKind(kind)
    if ( !def or !isstring(def.announce) ) then return end

    local name = isstring(targetName) and targetName != "" and targetName or marauth.language:Get("admin.client.moderation.announce.someone")
    local parts = {
        def.color or MARAUTH_COLOR_WARNING, marauth.language:Get("admin.client.moderation.announce.tag", marauth.typography.Upper(marauth.language:Translate(def.name))),
        ANNOUNCE_NAME_COLOR, name,
        ANNOUNCE_BODY_COLOR, marauth.language:Get("admin.client.moderation.announce.body", def.announce, self:FormatWindow(kind, seconds)),
    }

    if ( isstring(reason) and reason != "" ) then
        parts[#parts + 1] = ANNOUNCE_REASON_COLOR
        parts[#parts + 1] = marauth.language:Get("admin.client.moderation.announce.reason", reason)
    end

    chat.AddText(unpack(parts))
    chat.PlaySound()
end

net.Receive("marauth.moderation.announce", function()
    local kind = net.ReadString()
    local targetName = net.ReadString()
    local seconds = net.ReadDouble()
    local reason = net.ReadString()

    moderation:ShowAnnouncement(kind, targetName, seconds, reason)
end)

-- ---------------------------------------------------------------------------
-- Warnings
-- ---------------------------------------------------------------------------

net.Receive("marauth.moderation.warned", function()
    local entries = net.ReadTable(true)
    if ( !istable(entries) ) then return end

    for i = 1, #entries do
        if ( istable(entries[i]) and isstring(entries[i].uid) ) then
            moderation.warnings[#moderation.warnings + 1] = entries[i]
        end
    end

    moderation:ShowNextWarning()
end)

--- Shows the oldest warning still waiting, one at a time, and marks it read once it is closed. A warning that arrives while another is open waits its turn.
---@realm client
function moderation:ShowNextWarning()
    if ( IsValid(self.warningModal) or #self.warnings == 0 ) then return end

    local entry = table.remove(self.warnings, 1)
    local reason = isstring(entry.reason) and entry.reason != "" and entry.reason or marauth.language:Get("admin.client.moderation.warning.noreason")
    local wide = math.min(ScreenScale(190), ScrW() * 0.9)
    local lines = kit.WrapText(reason, "marauth.kit.body", wide - ScreenScale(16))
    local _, lineTall = kit.TextSize("A", "marauth.kit.body")

    local modal = kit.Modal(marauth.language:Get("admin.client.moderation.warning.title"), wide, ScreenScale(70) + math.max(1, #lines) * lineTall)
    self.warningModal = modal

    kit.Body(modal, marauth.language:Get("admin.client.moderation.warning.from", entry.issuedByName or marauth.language:Get("admin.client.moderation.warning.staff"), os.date("%Y-%m-%d %H:%M", tonumber(entry.issuedAt) or os.time())), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")
    kit.Body(modal, reason, MARAUTH_COLOR_WHITE_80)
    kit.Body(modal, marauth.language:Get("admin.client.moderation.warning.record"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small")

    local confirm = kit.Action(modal, marauth.language:Get("admin.client.moderation.warning.understand"), function()
        modal:Close()
    end, { accent = MARAUTH_COLOR_WARNING, bPrimary = true })

    confirm:Dock(BOTTOM)
    confirm:SetTall(ScreenScale(12))

    local uid = entry.uid
    modal.OnClose = function()
        local uids = { uid }

        net.Start("marauth.moderation.seen")
            net.WriteUInt(#uids, 16)
            for i = 1, #uids do
                net.WriteString(uids[i])
            end
        net.SendToServer()

        timer.Simple(0.3, function()
            moderation:ShowNextWarning()
        end)
    end

    surface.PlaySound("buttons/button17.wav")
end

-- ---------------------------------------------------------------------------
-- Voice
-- ---------------------------------------------------------------------------

--- Reminds a gagged player that nobody can hear them, at most every few seconds.
---@realm client
---@param client Player The player who started talking.
function moderation:OnPlayerStartVoice(client)
    if ( client != self:GetLocalPlayer() ) then return end

    local gag = self:GetOwnRestriction(MARAUTH_MODERATION_KIND_GAG)
    if ( !gag ) then return end
    if ( ( self.nextGagReminder or 0 ) > RealTime() ) then return end

    self.nextGagReminder = RealTime() + GAG_REMINDER_INTERVAL

    local line = marauth.language:Get("admin.client.moderation.gag.reminder")
    if ( ( tonumber(gag.expires) or 0 ) > 0 ) then
        line = marauth.language:Get("admin.client.moderation.gag.reminder.timed", marauth.util:FormatDuration(gag.expires - os.time()))
    end

    marauth.notifications:Add(line, 5, MARAUTH_TYPE_WARNING)
end

hook.Add("PlayerStartVoice", "marauth.admin.moderation.voice", function(client)
    moderation:OnPlayerStartVoice(client)
end)

-- ---------------------------------------------------------------------------
-- Records stores
-- ---------------------------------------------------------------------------

--- Files the restrictions one account is under, as the server last reported them.
---@realm client
---@param steamID64 string
---@param standing? table Kind -> expiry, 0 for never.
function moderation:SetStanding(steamID64, standing)
    if ( !isstring(steamID64) ) then return end

    self.standing[steamID64] = istable(standing) and standing or {}
end

--- The restrictions one account is under, with anything that ran out since dropped.
---@realm client
---@param steamID64 string
---@return table standing Kind -> expiry, 0 for never.
function moderation:GetStanding(steamID64)
    local standing = {}

    for kind, expires in pairs(self.standing[steamID64] or {}) do
        if ( marauth.util:IsDeadlineLive(expires) ) then
            standing[kind] = expires
        end
    end

    return standing
end

--- Files the standing every person in a list arrived with.
---@realm client
---@param people table
local function fileStanding(people)
    for i = 1, #people do
        if ( istable(people[i]) and istable(people[i].standing) ) then
            moderation:SetStanding(people[i].steamID64, people[i].standing)
        end
    end
end

--- Asks for the people the Records section opens on.
---@realm client
function moderation:RequestDirectory()
    net.Start("marauth.records.directory")
    net.SendToServer()
end

--- Searches everyone who has ever joined.
---@realm client
---@param text string
function moderation:RequestSearch(text)
    text = string.Trim(tostring(text or ""))
    if ( text == "" ) then return end

    self.search = { text = text, people = {}, bPending = true }

    net.Start("marauth.records.search")
        net.WriteString(text)
    net.SendToServer()

    hook.Run("OnRecordsSearchUpdated", text)
end

--- Asks for one person's profile, unless a fresh copy is already here.
---@realm client
---@param steamID64 string
---@param bForce? boolean Ask even when the copy here is fresh.
function moderation:RequestProfile(steamID64, bForce)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    local cached = self.profiles[steamID64]
    if ( !bForce and cached and cached.requestedAt and RealTime() - cached.requestedAt < PROFILE_FRESH ) then return end

    self.profiles[steamID64] = {
        requestedAt = RealTime(),
        data = cached and cached.data or nil,
        platform = { bPending = true, data = cached and cached.platform and cached.platform.data or nil },
    }

    net.Start("marauth.records.profile")
        net.WriteString(steamID64)
    net.SendToServer()
end

--- What is known about one person so far.
---@realm client
---@param steamID64 string
---@return table|nil profile `{ data, platform = { bPending, bOk, data, code, message } }`.
function moderation:GetProfile(steamID64)
    return self.profiles[steamID64]
end

net.Receive("marauth.records.directory", function()
    local packed = net.ReadData(net.ReadUInt(16))

    local directory = moderation:Unpack(packed)
    if ( !directory ) then return end

    moderation.directory = {
        restricted = istable(directory.restricted) and directory.restricted or {},
        recent = istable(directory.recent) and directory.recent or {},
        bLoaded = true,
    }
    moderation.bPlatformAvailable = directory.bPlatform == true

    fileStanding(moderation.directory.restricted)
    fileStanding(moderation.directory.recent)

    hook.Run("OnRecordsDirectoryUpdated")
end)

net.Receive("marauth.records.search", function()
    local text = net.ReadString()
    local packed = net.ReadData(net.ReadUInt(16))

    if ( !isstring(text) or text != moderation.search.text ) then return end

    local result = moderation:Unpack(packed)

    moderation.search = {
        text = text,
        people = result and istable(result.people) and result.people or {},
        bPending = false,
    }

    fileStanding(moderation.search.people)

    hook.Run("OnRecordsSearchUpdated", text)
end)

net.Receive("marauth.records.profile", function()
    local steamID64 = net.ReadString()
    local packed = net.ReadData(net.ReadUInt(16))

    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    local data = moderation:Unpack(packed)
    if ( !data ) then return end

    local profile = moderation.profiles[steamID64] or { requestedAt = RealTime(), platform = { bPending = true } }
    profile.data = data
    moderation.profiles[steamID64] = profile

    moderation:SetStanding(steamID64, data.standing)

    hook.Run("OnRecordsProfileUpdated", steamID64)
end)

net.Receive("marauth.records.platform", function()
    local steamID64 = net.ReadString()
    local bOk = net.ReadBool()
    local packed = net.ReadData(net.ReadUInt(16))
    local code = net.ReadString()
    local message = net.ReadString()

    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    local profile = moderation.profiles[steamID64] or { requestedAt = RealTime() }
    profile.platform = {
        bPending = false,
        bOk = bOk == true,
        data = bOk and moderation:Unpack(packed) or nil,
        code = isstring(code) and code or "",
        message = marauth.language:Translate(isstring(message) and message or ""),
    }
    moderation.profiles[steamID64] = profile

    hook.Run("OnRecordsProfileUpdated", steamID64)
end)

net.Receive("marauth.records.touch", function()
    local steamID64 = net.ReadString()
    local standing = net.ReadTable()

    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    moderation:SetStanding(steamID64, standing)

    if ( moderation.profiles[steamID64] ) then
        moderation.profiles[steamID64].requestedAt = nil
    end

    hook.Run("OnRecordsStandingUpdated", steamID64)
end)

net.Receive("marauth.records.platform.state", function()
    local bAvailable = net.ReadBool()

    moderation.bPlatformAvailable = bAvailable == true

    for _, profile in pairs(moderation.profiles) do
        profile.requestedAt = nil
    end

    hook.Run("OnRecordsPlatformState", moderation.bPlatformAvailable)
end)

net.Receive("marauth.records.open", function()
    local steamID64 = net.ReadString()

    moderation:OpenRecords(marauth.util:IsSteamID64(steamID64) and steamID64 or nil)
end)

--- Opens the Records section of the F1 menu, on one person's profile when given. A Records section already on screen is pointed at them instead of the menu being reopened.
---@realm client
---@param steamID64? string
function moderation:OpenRecords(steamID64)
    self.pendingFocus = steamID64

    if ( hook.Run("OnRecordsFocusRequested", steamID64) == true ) then return end

    marauth.ui.tabLast = "marauth.tab.admin"
    marauth.admin.sectionLast = "records"

    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Remove()
    end

    vgui.Create("marauth.tab")
end

-- ---------------------------------------------------------------------------
-- Merged records
-- ---------------------------------------------------------------------------

--- Where a record came from, as a short label phrase key.
local ORIGINS = {
    game = "admin.client.records.origin.game",
    panel = "admin.client.records.origin.website",
    discord = "admin.client.records.origin.discord",
    anticheat = "admin.client.records.origin.anticheat",
}

--- How far a record from this server has travelled to the website, as a phrase key.
local SYNC_LABELS = {
    [MARAUTH_MODERATION_SYNC_PENDING] = "admin.client.records.sync.pending",
    [MARAUTH_MODERATION_SYNC_LIFTING] = "admin.client.records.sync.lifting",
    [MARAUTH_MODERATION_SYNC_SYNCED]  = "admin.client.records.sync.synced",
    [MARAUTH_MODERATION_SYNC_LOCAL]   = "admin.client.records.sync.local",
}

--- Platform statuses in this addon's words.
local PLATFORM_STATUSES = {
    active = MARAUTH_MODERATION_STATUS_ACTIVE,
    expired = MARAUTH_MODERATION_STATUS_EXPIRED,
    revoked = MARAUTH_MODERATION_STATUS_LIFTED,
    voided = MARAUTH_MODERATION_STATUS_VOIDED,
    recorded = MARAUTH_MODERATION_STATUS_RECORDED,
}

--- The label for where a record came from.
---@realm client
---@param record table
---@return string origin
function moderation:GetOriginLabel(record)
    if ( record.bOtherServer ) then return marauth.language:Get("admin.client.records.origin.other") end

    return marauth.language:Get(ORIGINS[record.source] or "admin.client.records.origin.website")
end

--- The label for how far a record has travelled to the website, or nil for one that started there.
---@realm client
---@param record table
---@return string|nil label
function moderation:GetSyncLabel(record)
    if ( record.bPlatformOnly or record.bManaged ) then return nil end

    local key = SYNC_LABELS[record.syncState]
    if ( !key ) then return nil end

    return marauth.language:Get(key)
end

--- Every record held on one person, from this server and from the website, newest first. A record from here that the website also holds appears once, carrying what the website says about it; a record only the website holds is added as it is.
---@realm client
---@param steamID64 string
---@return table records
function moderation:GetMergedRecords(steamID64)
    local profile = self.profiles[steamID64]
    if ( !profile or !istable(profile.data) ) then return {} end

    local records = {}
    local byPlatformID = {}
    local byUID = {}

    for _, raw in ipairs(profile.data.records or {}) do
        local record = table.Copy(raw)
        record.status = self:GetStatus(record)
        records[#records + 1] = record

        byUID[record.uid] = record

        if ( isstring(record.platformID) and record.platformID != "" ) then
            byPlatformID[record.platformID] = record
        end
    end

    local platform = profile.platform and profile.platform.data

    for _, raw in ipairs(platform and platform.records or {}) do
        local status = PLATFORM_STATUSES[raw.status] or MARAUTH_MODERATION_STATUS_RECORDED
        local twin = byPlatformID[raw.platformID] or ( raw.ref != "" and byUID[raw.ref] ) or nil

        if ( twin ) then
            twin.platformID = raw.platformID
            twin.points = raw.points
            twin.appeals = raw.appeals
            twin.bOpenAppeal = raw.bOpenAppeal

            if ( ( status == MARAUTH_MODERATION_STATUS_LIFTED or status == MARAUTH_MODERATION_STATUS_VOIDED ) and twin.status != status ) then
                twin.status = status
                twin.bChangedOnWebsite = true
            end

            continue
        end

        records[#records + 1] = {
            uid = "platform:" .. raw.platformID,
            platformID = raw.platformID,
            kind = raw.kind,
            reason = raw.reason,
            issuedAt = raw.issuedAt,
            expires = raw.expires,
            issuedByName = raw.issuedByName,
            status = status,
            source = raw.source,
            points = raw.points,
            appeals = raw.appeals,
            bOpenAppeal = raw.bOpenAppeal,
            bPublic = raw.bPublic,
            bPlatformOnly = true,
            bOtherServer = raw.source == "game",
        }
    end

    table.sort(records, function(a, b) return ( a.issuedAt or 0 ) > ( b.issuedAt or 0 ) end)

    return records
end
