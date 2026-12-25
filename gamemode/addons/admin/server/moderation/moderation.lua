--- Server half of moderation: the record table, the cache of restrictions in force that every chat line and voice stream is checked against, and the actions behind the commands and the Records panel.
---
--- Every record is written here first and only then offered to the platform, so a sanction issued while the platform is unreachable still applies at once and reaches the website once the link is back.
---@realm server

local moderation = marauth.admin.moderation

-- One row per sanction, never deleted. A lifted restriction or a struck record keeps its row with `removedAt` set, so a person's history survives the decision being reversed. `uid` is the record's identity everywhere else: the platform knows the record by it, which is what makes a retried send land once.
marauth.database.tables.sanctions = marauth.database.tables.sanctions or {
    key = "sanctions",
    primaryKey = "id",
    columns = {
        {"id",         "INT NOT NULL AUTO_INCREMENT"},
        {"uid",        "VARCHAR(32) NOT NULL"},
        {"kind",       "VARCHAR(16) NOT NULL"},
        {"steamID64",  "VARCHAR(20) NOT NULL"},
        {"name",       "VARCHAR(64)"},
        {"reason",     "VARCHAR(512)"},
        {"issuedBy",   "VARCHAR(20)"},
        {"issuedAt",   "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"expires",    "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"removedBy",  "VARCHAR(20)"},
        {"removedAt",  "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"platformID", "VARCHAR(40)"},
        {"syncState",  "VARCHAR(16) NOT NULL DEFAULT 'pending'"},
        {"data",       "TEXT"},
    },
}

-- Local restrictions in force, keyed SteamID64 -> uid. Lifted and lapsed records are evicted, so a chat line never walks history.
moderation.active = moderation.active or {}

-- Restrictions the platform holds that did not start on this server, keyed SteamID64 -> platform sanction id. Replaced whole by every snapshot the platform sends.
moderation.managed = moderation.managed or {}

-- Names last seen for accounts, so a record issued against somebody offline still says who it was.
moderation.names = moderation.names or {}

moderation.bReady = moderation.bReady == true
moderation.uidCounter = moderation.uidCounter or 0

local HYDRATE_RETRY_DELAY = 10
local HYDRATE_MAX_ATTEMPTS = 6

--- The kinds the chat and voice hooks enforce from this cache. Bans are enforced by `marauth.ban` at the connect gate instead.
local ENFORCED_KINDS = {
    MARAUTH_MODERATION_KIND_MUTE,
    MARAUTH_MODERATION_KIND_GAG,
    MARAUTH_MODERATION_KIND_OOC,
}

--- What the player is told when something happens to them, as phrase keys. `timed` and `permanent` are the sentence for a restriction with and without a window, each with a `Reason` variant; `ended` is said when the time runs out, `lifted` when staff end it early.
local NOTICES = {
    [MARAUTH_MODERATION_KIND_MUTE] = { timed = "admin.server.moderation.notice.mute.timed", timedReason = "admin.server.moderation.notice.mute.timed.reason", permanent = "admin.server.moderation.notice.mute.permanent", permanentReason = "admin.server.moderation.notice.mute.permanent.reason", ended = "@admin.server.moderation.notice.mute.ended", lifted = "@admin.server.moderation.notice.mute.lifted" },
    [MARAUTH_MODERATION_KIND_GAG]  = { timed = "admin.server.moderation.notice.gag.timed", timedReason = "admin.server.moderation.notice.gag.timed.reason", permanent = "admin.server.moderation.notice.gag.permanent", permanentReason = "admin.server.moderation.notice.gag.permanent.reason", ended = "@admin.server.moderation.notice.gag.ended", lifted = "@admin.server.moderation.notice.gag.lifted" },
    [MARAUTH_MODERATION_KIND_OOC]  = { timed = "admin.server.moderation.notice.ooc.timed", timedReason = "admin.server.moderation.notice.ooc.timed.reason", permanent = "admin.server.moderation.notice.ooc.permanent", permanentReason = "admin.server.moderation.notice.ooc.permanent.reason", ended = "@admin.server.moderation.notice.ooc.ended", lifted = "@admin.server.moderation.notice.ooc.lifted" },
}

--- The lower-case noun each kind is named by inside a sentence, as phrase references, keyed by kind. A kind without one falls back to its capitalised name.
moderation.kindWords = moderation.kindWords or {
    [MARAUTH_MODERATION_KIND_WARN] = "@admin.server.moderation.word.warn",
    [MARAUTH_MODERATION_KIND_KICK] = "@admin.server.moderation.word.kick",
    [MARAUTH_MODERATION_KIND_BAN]  = "@admin.server.moderation.word.ban",
    [MARAUTH_MODERATION_KIND_MUTE] = "@admin.server.moderation.word.mute",
    [MARAUTH_MODERATION_KIND_GAG]  = "@admin.server.moderation.word.gag",
    [MARAUTH_MODERATION_KIND_OOC]  = "@admin.server.moderation.word.ooc",
    [MARAUTH_MODERATION_KIND_NOTE] = "@admin.server.moderation.word.note",
}

--- The lower-case verb each kind takes in "to be ...", as phrase references, keyed by kind.
moderation.kindTags = moderation.kindTags or {
    [MARAUTH_MODERATION_KIND_WARN] = "@admin.server.moderation.tag.warn",
    [MARAUTH_MODERATION_KIND_KICK] = "@admin.server.moderation.tag.kick",
    [MARAUTH_MODERATION_KIND_BAN]  = "@admin.server.moderation.tag.ban",
    [MARAUTH_MODERATION_KIND_MUTE] = "@admin.server.moderation.tag.mute",
    [MARAUTH_MODERATION_KIND_GAG]  = "@admin.server.moderation.tag.gag",
    [MARAUTH_MODERATION_KIND_OOC]  = "@admin.server.moderation.tag.ooc",
    [MARAUTH_MODERATION_KIND_NOTE] = "@admin.server.moderation.tag.note",
}

--- Resolves whoever acted into an id and a display name. Takes a Player, a bare SteamID64, a `{ steamID64, name }` pair for actors that are not people (the platform), or nothing for the console.
---@realm server
---@param staff? Player|string|table
---@return string steamID64 The actor's id, or `"CONSOLE"`.
---@return string name
function moderation:ResolveStaff(staff)
    if ( IsValid(staff) and staff:IsPlayer() ) then return staff:SteamID64(), staff:SteamName() end

    if ( istable(staff) and isstring(staff.steamID64) ) then
        return staff.steamID64, isstring(staff.name) and staff.name or staff.steamID64
    end

    if ( isstring(staff) and marauth.util:IsSteamID64(staff) ) then
        local online = player.GetBySteamID64(staff)

        return staff, IsValid(online) and online:SteamName() or ( self.names[staff] or staff )
    end

    return "CONSOLE", "Console"
end

--- A fresh id for one record. Hashed rather than counted, because the platform keeps records from every server side by side and two servers counting from one would collide.
---@realm server
---@return string uid
function moderation:NewUID()
    self.uidCounter = self.uidCounter + 1

    return string.sub(util.SHA256(SysTime() .. ":" .. os.time() .. ":" .. self.uidCounter .. ":" .. math.random(1, 2147483647)), 1, 24)
end

--- Remembers the name an account was last seen under.
---@realm server
---@param steamID64 string
---@param name? string
function moderation:RememberName(steamID64, name)
    if ( !marauth.util:IsSteamID64(steamID64) or !isstring(name) or name == "" ) then return end

    self.names[steamID64] = string.sub(name, 1, MARAUTH_MODERATION_NAME_MAX)
end

--- The name an account is known by here: their Steam name while connected, else the last one remembered.
---@realm server
---@param steamID64 string
---@return string|nil name
function moderation:GetKnownName(steamID64)
    local online = player.GetBySteamID64(steamID64)
    if ( IsValid(online) ) then return online:SteamName() end

    return self.names[steamID64]
end

--- Whether a staff member may act on an account. Nobody may act on themselves, a connected target is answered by immunity, and an offline one from the usergroup cached against the account, exactly as the ban service answers it, so logging off is never the way around a rank.
---@realm server
---@param staff? Player|string|table
---@param steamID64 string
---@return boolean bAllowed
---@return string|nil refusal
function moderation:CanTarget(staff, steamID64)
    if ( !IsValid(staff) or !staff:IsPlayer() ) then return true end
    if ( staff:SteamID64() == steamID64 ) then return false, "@admin.server.moderation.self" end

    local target = player.GetBySteamID64(steamID64)
    if ( IsValid(target) ) then
        if ( staff:CanTarget(target) ) then return true end

        return false, marauth.language:Pack("admin.server.moderation.outranks", target:SteamName())
    end

    if ( istable(marauth.ban) and isfunction(marauth.ban.CanStaffBan) and !marauth.ban:CanStaffBan(staff, steamID64) ) then
        return false, "@admin.server.moderation.outranks.account"
    end

    return true
end

-- ---------------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------------

--- Reads one database row into a record. Every numeric column is coerced because SQLite hands them all back as strings, and `"0"` is truthy in Lua.
---@realm server
---@param row table
---@return table|nil entry
function moderation:RowToEntry(row)
    if ( !istable(row) ) then return nil end
    if ( !self:IsValidKind(row.kind) or !isstring(row.uid) or row.uid == "" ) then return nil end

    return {
        id         = tonumber(row.id) or 0,
        uid        = row.uid,
        kind       = row.kind,
        steamID64  = isstring(row.steamID64) and row.steamID64 or "",
        name       = isstring(row.name) and row.name or "",
        reason     = isstring(row.reason) and row.reason or "",
        issuedBy   = isstring(row.issuedBy) and row.issuedBy or "CONSOLE",
        issuedAt   = tonumber(row.issuedAt) or 0,
        expires    = tonumber(row.expires) or 0,
        removedBy  = isstring(row.removedBy) and row.removedBy or "",
        removedAt  = tonumber(row.removedAt) or 0,
        platformID = isstring(row.platformID) and row.platformID or "",
        syncState  = isstring(row.syncState) and row.syncState or MARAUTH_MODERATION_SYNC_LOCAL,
        data       = marauth.util:DecodeJSON(row.data, {}),
    }
end

--- Builds a new record. Nothing is stored until `Store` runs.
---@realm server
---@param kind string
---@param steamID64 string
---@param name string
---@param seconds? number
---@param reason string
---@param staff? Player|string|table
---@return table entry
function moderation:CreateEntry(kind, steamID64, name, seconds, reason, staff)
    local staffID64, staffName = self:ResolveStaff(staff)
    local duration = self:IsRestriction(kind) and math.max(0, math.floor(tonumber(seconds) or 0)) or 0
    local now = os.time()

    return {
        id         = 0,
        uid        = self:NewUID(),
        kind       = kind,
        steamID64  = steamID64,
        name       = name,
        reason     = reason,
        issuedBy   = staffID64,
        issuedAt   = now,
        expires    = duration > 0 and ( now + duration ) or 0,
        removedBy  = "",
        removedAt  = 0,
        platformID = "",
        syncState  = self:ShouldSync() and MARAUTH_MODERATION_SYNC_PENDING or MARAUTH_MODERATION_SYNC_LOCAL,
        data       = {
            issuedByName = staffName,
            duration = duration,
        },
    }
end

--- Writes a new record.
---@realm server
---@param entry table
function moderation:Store(entry)
    local query = marauth.mysql:Insert(marauth.database:Table("sanctions"))
    query:Insert("uid", entry.uid)
    query:Insert("kind", entry.kind)
    query:Insert("steamID64", entry.steamID64)
    query:Insert("name", entry.name)
    query:Insert("reason", entry.reason)
    query:Insert("issuedBy", entry.issuedBy)
    query:Insert("issuedAt", entry.issuedAt)
    query:Insert("expires", entry.expires)
    query:Insert("removedAt", entry.removedAt)
    query:Insert("platformID", entry.platformID)
    query:Insert("syncState", entry.syncState)
    query:Insert("data", util.TableToJSON(entry.data))

    query:Callback(function(result, status, lastInsertID)
        if ( status == false ) then
            marauth.util:PrintError("[moderation] failed to store the " .. entry.kind .. " on " .. entry.steamID64 .. ": " .. tostring(result))
            return
        end

        entry.id = tonumber(lastInsertID) or entry.id
    end)

    query:Execute()
end

--- Writes how a record left: who lifted or struck it, when, and why.
---@realm server
---@param entry table
function moderation:SaveRemoval(entry)
    local query = marauth.mysql:Update(marauth.database:Table("sanctions"))
    query:Update("removedBy", entry.removedBy)
    query:Update("removedAt", entry.removedAt)
    query:Update("syncState", entry.syncState)
    query:Update("data", util.TableToJSON(entry.data))
    query:Where("uid", entry.uid)
    query:Execute()
end

--- Writes how far a record has travelled to the platform. Leaves `data` alone, because the copy being synced may have been read back before somebody else wrote to it.
---@realm server
---@param entry table
function moderation:SaveSync(entry)
    local query = marauth.mysql:Update(marauth.database:Table("sanctions"))
    query:Update("platformID", entry.platformID)
    query:Update("syncState", entry.syncState)
    query:Where("uid", entry.uid)
    query:Execute()
end

--- Writes a record's `data` bag.
---@realm server
---@param entry table
function moderation:SaveData(entry)
    local query = marauth.mysql:Update(marauth.database:Table("sanctions"))
    query:Update("data", util.TableToJSON(entry.data))
    query:Where("uid", entry.uid)
    query:Execute()
end

--- Reads records straight from SQL and hands them to a callback, newest first. The cache only ever holds restrictions in force, so anything about history comes from here.
---@realm server
---@param build fun(query: table) Adds the `Where` clauses.
---@param limit number
---@param callback fun(entries: table)
---@param bOldestFirst? boolean Read oldest first instead.
function moderation:Select(build, limit, callback, bOldestFirst)
    local query = marauth.mysql:Select(marauth.database:Table("sanctions"))
    build(query)

    if ( bOldestFirst ) then
        query:OrderByAsc("issuedAt")
    else
        query:OrderByDesc("issuedAt")
    end

    query:Limit(limit)

    query:Callback(function(result, status)
        local entries = {}

        if ( status != false and istable(result) ) then
            for i = 1, #result do
                local entry = moderation:RowToEntry(result[i])
                if ( entry ) then
                    entries[#entries + 1] = entry
                end
            end
        end

        callback(entries)
    end)

    query:Execute()
end

--- Finds one record by its uid, from the cache when it is a restriction in force and from SQL otherwise.
---@realm server
---@param uid string
---@param callback fun(entry: table|nil)
function moderation:FindEntry(uid, callback)
    for _, entries in pairs(self.active) do
        if ( entries[uid] ) then return callback(entries[uid]) end
    end

    self:Select(function(query)
        query:Where("uid", uid)
    end, 1, function(entries)
        callback(entries[1])
    end)
end

-- ---------------------------------------------------------------------------
-- Cache
-- ---------------------------------------------------------------------------

--- Files a local record in the cache of restrictions in force, or drops it back out when it no longer applies.
---@realm server
---@param entry table
function moderation:Cache(entry)
    if ( !self:IsRestriction(entry.kind) or entry.kind == MARAUTH_MODERATION_KIND_BAN ) then return end

    local entries = self.active[entry.steamID64]

    if ( !self:IsActive(entry) ) then
        if ( !entries ) then return end

        entries[entry.uid] = nil

        if ( next(entries) == nil ) then
            self.active[entry.steamID64] = nil
        end

        return
    end

    if ( !entries ) then
        entries = {}
        self.active[entry.steamID64] = entries
    end

    entries[entry.uid] = entry
end

--- The restriction of one kind in force on an account, local or from the platform. When several overlap the one that lasts longest wins, a permanent one above all.
---@realm server
---@param steamID64 string
---@param kind string
---@return table|nil entry
function moderation:GetRestriction(steamID64, kind)
    local best = nil

    for _, source in ipairs({ self.active[steamID64] or {}, self.managed[steamID64] or {} }) do
        for _, entry in pairs(source) do
            if ( entry.kind == kind and self:IsActive(entry) and self:Outlasts(entry, best) ) then
                best = entry
            end
        end
    end

    return best
end

--- Whether one restriction lasts longer than another, a permanent one above all.
---@realm server
---@param entry table
---@param other? table
---@return boolean bLonger
function moderation:Outlasts(entry, other)
    if ( !other ) then return true end

    local otherExpires = tonumber(other.expires) or 0
    if ( otherExpires == 0 ) then return false end

    local expires = tonumber(entry.expires) or 0

    return expires == 0 or expires > otherExpires
end

--- Whether an account is under a restriction of one kind right now.
---@realm server
---@param steamID64 string
---@param kind string
---@return boolean bRestricted
function moderation:HasRestriction(steamID64, kind)
    return self:GetRestriction(steamID64, kind) != nil
end

--- The ban standing on an account, read as a record so it can sit beside the other restrictions.
---@realm server
---@param steamID64 string
---@return table|nil entry
function moderation:GetBanStanding(steamID64)
    if ( !istable(marauth.ban) or !isfunction(marauth.ban.GetEntry) ) then return nil end

    local ban = marauth.ban:GetEntry(MARAUTH_BAN_KIND_STEAMID, steamID64)
    if ( !istable(ban) or !marauth.ban:IsEntryActive(ban) ) then return nil end

    return {
        uid = "ban:" .. tostring(ban.id),
        kind = MARAUTH_MODERATION_KIND_BAN,
        steamID64 = steamID64,
        reason = ban.reason,
        issuedAt = ban.bannedAt,
        expires = ban.expires,
        removedAt = 0,
        data = { issuedByName = marauth.ban:GetStaffName(ban) },
    }
end

--- Every restriction in force on an account, keyed by kind.
---@realm server
---@param steamID64 string
---@return table standing
function moderation:GetStanding(steamID64)
    local standing = {}

    for i = 1, #ENFORCED_KINDS do
        local kind = ENFORCED_KINDS[i]
        standing[kind] = self:GetRestriction(steamID64, kind)
    end

    standing[MARAUTH_MODERATION_KIND_BAN] = self:GetBanStanding(steamID64)

    return standing
end

--- The standing as the panel needs it: each kind in force and when it ends, 0 for never.
---@realm server
---@param steamID64 string
---@return table standing
function moderation:PackStanding(steamID64)
    local packed = {}

    for kind, entry in pairs(self:GetStanding(steamID64)) do
        packed[kind] = tonumber(entry.expires) or 0
    end

    return packed
end

--- Tells a player what they are under right now, so their client can explain why their chat or voice went quiet.
---@realm server
---@param client Player
function moderation:SendState(client)
    if ( !IsValid(client) ) then return end

    local state = {}
    local steamID64 = client:SteamID64()

    for i = 1, #ENFORCED_KINDS do
        local entry = self:GetRestriction(steamID64, ENFORCED_KINDS[i])
        if ( entry ) then
            state[entry.kind] = {
                expires = tonumber(entry.expires) or 0,
                reason = entry.reason,
            }
        end
    end

    net.Start("marauth.moderation.state")
        net.WriteTable(state)
    net.Send(client)
end

--- Everyone who may read records and is connected right now.
---@realm server
---@return table viewers
function moderation:GetViewers()
    local viewers = {}

    for _, client in player.Iterator() do
        if ( IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_RECORDS_VIEW) ) then
            viewers[#viewers + 1] = client
        end
    end

    return viewers
end

--- Brings one account up to date everywhere it shows: their own client, and every staff member with Records open.
---@realm server
---@param steamID64 string
function moderation:Refresh(steamID64)
    local client = player.GetBySteamID64(steamID64)
    if ( IsValid(client) ) then
        self:SendState(client)
    end

    local viewers = self:GetViewers()
    if ( #viewers == 0 ) then return end

    local standing = self:PackStanding(steamID64)

    net.Start("marauth.records.touch")
        net.WriteString(steamID64)
        net.WriteTable(standing)
    net.Send(viewers)
end

-- ---------------------------------------------------------------------------
-- Telling people
-- ---------------------------------------------------------------------------

--- Writes one line into the private staff feed the admin addon already keeps in chat.
---@realm server
---@param sentence string A sentence, or a phrase reference the reader's client resolves.
function moderation:NotifyStaff(sentence)
    local receivers = self:GetViewers()
    if ( #receivers == 0 ) then return end

    net.Start("marauth.admin.activity")
        net.WriteString("admin.server.activity.line")
        net.WriteTable({ sentence }, true)
    net.Send(receivers)
end

--- Announces a sanction to everyone, when the config asks for that kind to be announced. Names the player and never the staff member; the reason travels only while `MARAUTH_CONFIG_MODERATION_ANNOUNCE_REASON` is on. Each client words the line itself from the kind's `announce` phrase.
---@realm server
---@param kind string
---@param targetName string
---@param seconds? number
---@param reason? string
function moderation:Announce(kind, targetName, seconds, reason)
    local enabled = istable(MARAUTH_CONFIG_MODERATION_ANNOUNCE) and MARAUTH_CONFIG_MODERATION_ANNOUNCE or {}
    local def = self:GetKind(kind)
    if ( !enabled[kind] or !def or !def.announce ) then return end

    local bShowReason = MARAUTH_CONFIG_MODERATION_ANNOUNCE_REASON == true and isstring(reason)

    net.Start("marauth.moderation.announce")
        net.WriteString(kind)
        net.WriteString(targetName)
        net.WriteDouble(math.max(0, math.floor(tonumber(seconds) or 0)))
        net.WriteString(bShowReason and reason or "")
    net.Broadcast()
end

--- Tells the target what just happened to them. A warning opens a dialog they have to acknowledge; a restriction is a notification; a kick removes them, last, because the player is gone the moment it runs.
---@realm server
---@param entry table
---@param target? Player
function moderation:Deliver(entry, target)
    if ( !IsValid(target) ) then return end

    if ( entry.kind == MARAUTH_MODERATION_KIND_WARN ) then
        self:SendWarnings(target, { entry })
        return
    end

    if ( entry.kind == MARAUTH_MODERATION_KIND_KICK ) then
        local url = isstring(MARAUTH_CONFIG_BAN_URL) and MARAUTH_CONFIG_BAN_URL or ""
        local message = isstring(MARAUTH_CONFIG_MODERATION_KICK_MESSAGE) and marauth.language:Translate(MARAUTH_CONFIG_MODERATION_KICK_MESSAGE) or marauth.language:Get("admin.server.moderation.kick.message")
        message = string.Replace(message, "{reason}", entry.reason != "" and entry.reason or marauth.language:Get("admin.server.moderation.noreason"))
        message = string.Trim(string.Replace(message, "{url}", url))

        target:Kick(message, "moderation")
        return
    end

    local notice = NOTICES[entry.kind]
    if ( !notice ) then return end

    local bReason = entry.reason != ""

    if ( ( tonumber(entry.data.duration) or 0 ) > 0 ) then
        local key = bReason and notice.timedReason or notice.timed
        return target:Notify(marauth.language:Pack(key, marauth.util:FormatDuration(entry.data.duration), entry.reason), MARAUTH_TYPE_WARNING, 12)
    end

    local key = bReason and notice.permanentReason or notice.permanent
    target:Notify(marauth.language:Pack(key, entry.reason), MARAUTH_TYPE_WARNING, 12)
end

--- Shows a player warnings they have not acknowledged yet. Each one is marked seen only once they close it, so a warning issued while they were offline is still read.
---@realm server
---@param client Player
---@param entries table Warning records.
function moderation:SendWarnings(client, entries)
    if ( !IsValid(client) or #entries == 0 ) then return end

    local packed = {}
    for i = 1, #entries do
        local entry = entries[i]

        packed[#packed + 1] = {
            uid = entry.uid,
            reason = entry.reason,
            issuedAt = entry.issuedAt,
            issuedByName = entry.data.issuedByName,
        }
    end

    net.Start("marauth.moderation.warned")
        net.WriteTable(packed, true)
    net.Send(client)
end

--- Looks for warnings a player has not seen, issued while they were away or before their last disconnect, and shows them.
---@realm server
---@param client Player
function moderation:DeliverPendingWarnings(client)
    if ( !IsValid(client) or client:IsBot() ) then return end

    local steamID64 = client:SteamID64()

    self:Select(function(query)
        query:Where("steamID64", steamID64)
        query:Where("kind", MARAUTH_MODERATION_KIND_WARN)
        query:Where("removedAt", 0)
    end, 10, function(entries)
        if ( !IsValid(client) ) then return end

        local unseen = {}
        for i = #entries, 1, -1 do
            if ( !entries[i].data.seenAt ) then
                unseen[#unseen + 1] = entries[i]
            end
        end

        moderation:SendWarnings(client, unseen)
    end)
end

--- Marks warnings as read once their player closes them. Only the player's own warnings are touched, whatever ids the client sends.
---@realm server
---@param client Player
---@param uids table
function moderation:AcknowledgeWarnings(client, uids)
    if ( !IsValid(client) or #uids == 0 ) then return end

    local steamID64 = client:SteamID64()

    self:Select(function(query)
        query:WhereIn("uid", uids)
        query:Where("steamID64", steamID64)
        query:Where("kind", MARAUTH_MODERATION_KIND_WARN)
    end, #uids, function(entries)
        for i = 1, #entries do
            local entry = entries[i]
            if ( entry.data.seenAt ) then continue end

            entry.data.seenAt = os.time()
            moderation:SaveData(entry)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------

--- Issues a sanction against an account. The record is stored and enforced at once, the player and staff are told, and the record is offered to the platform. A ban is handed to `marauth.ban`, which owns the connect gate and reports back through `OnBanIssued`, where its record is written.
---
--- Fires `CanPlayerIssueSanction(staff, kind, steamID64, seconds, reason)` once the target is checked, before anything is written; return false (and a reason) to refuse. Fires `OnPlayerModerated(entry, staff)` once the record is in force.
---@realm server
---@param kind string One of the `MARAUTH_MODERATION_KIND_*` values.
---@param steamID64 string The account.
---@param seconds? number How long a restriction lasts; 0 or nil is until lifted. Ignored for kinds that are not restrictions.
---@param reason? string What the staff member wrote.
---@param staff? Player|string|table Who issued it. Defaults to the console.
---@param opts? table `name` (the account's name, when it is not connected) and `bQuiet` (leave the staff feed alone, for callers that report themselves).
---@return boolean bSuccess
---@return table|string result The stored record, or why it was refused.
function moderation:Issue(kind, steamID64, seconds, reason, staff, opts)
    local def = self:GetKind(kind)
    if ( !def ) then return false, "@admin.server.moderation.kind.invalid" end
    if ( !marauth.util:IsSteamID64(steamID64) ) then return false, "@admin.server.moderation.account.invalid" end

    reason = self:CleanText(reason)
    if ( def.bNeedsReason and reason == "" ) then return false, marauth.language:Pack("admin.server.moderation.needsreason", def.name) end

    local bAllowed, refusal = self:CanTarget(staff, steamID64)
    if ( !bAllowed ) then return false, refusal end

    local bPermitted, permitReason = hook.Run("CanPlayerIssueSanction", staff, kind, steamID64, seconds, reason)
    if ( bPermitted == false ) then
        return false, isstring(permitReason) and permitReason or "@admin.server.moderation.refused"
    end

    opts = istable(opts) and opts or {}

    local target = player.GetBySteamID64(steamID64)
    if ( def.bNeedsOnline and !IsValid(target) ) then
        return false, marauth.language:Pack("admin.server.moderation.online", self.kindTags[kind] or def.tag)
    end

    local name = self:CleanText(isstring(opts.name) and opts.name != "" and opts.name or self:GetKnownName(steamID64) or "", MARAUTH_MODERATION_NAME_MAX)
    self:RememberName(steamID64, name)

    if ( kind == MARAUTH_MODERATION_KIND_BAN ) then
        return self:IssueBan(steamID64, seconds, reason, staff, name, opts)
    end

    local entry = self:CreateEntry(kind, steamID64, name, seconds, reason, staff)
    self:Store(entry)
    self:Cache(entry)

    local _, staffName = self:ResolveStaff(staff)
    local targetName = name != "" and name or steamID64

    marauth.util:Print("[moderation] " .. self:Describe(kind, staffName, targetName .. " (" .. steamID64 .. ")", entry.data.duration, reason))

    if ( !opts.bQuiet ) then
        self:NotifyStaff(self:Describe(kind, staffName, targetName, entry.data.duration, reason))
    end

    if ( !def.bPrivate ) then
        self:Announce(kind, name, entry.data.duration, reason)
    end

    marauth.player:ReportSanction(steamID64, kind, reason, entry.issuedBy, entry.data.duration)
    ProtectedCall(hook.Run, "OnPlayerModerated", entry, staff)

    self:PushEntry(entry)
    self:Refresh(steamID64)
    self:Deliver(entry, target)

    return true, entry
end

--- Hands a ban to the ban service. Its record is written by the `OnBanIssued` listener, so a ban issued any other way, by command or by the Bans section, reaches the records and the platform the same way.
---@realm server
---@param steamID64 string
---@param seconds? number
---@param reason string
---@param staff? Player|string|table
---@param name string
---@param opts table
---@return boolean bSuccess
---@return table|string result
function moderation:IssueBan(steamID64, seconds, reason, staff, name, opts)
    if ( !istable(marauth.ban) or !isfunction(marauth.ban.Ban) ) then return false, "@admin.server.moderation.noban" end

    local issuer = staff
    if ( istable(staff) and !IsValid(staff) ) then
        issuer = staff.steamID64
    end

    local bSuccess, result = marauth.ban:Ban(MARAUTH_BAN_KIND_STEAMID, steamID64, seconds, reason, issuer, { name = name })
    if ( !bSuccess ) then return false, result end

    if ( !opts.bQuiet ) then
        local _, staffName = self:ResolveStaff(staff)
        self:NotifyStaff(self:Describe(MARAUTH_MODERATION_KIND_BAN, staffName, name != "" and name or steamID64, seconds, reason))
    end

    return true, result
end

--- Lifts a restriction early, or strikes a record off. The row is kept and marked, with who did it and why, and the change is offered to the platform. Fires `OnModerationLifted(entry, staff)`.
---@realm server
---@param entry table The record.
---@param staff? Player|string|table Who lifted it.
---@param reason? string Why.
---@param opts? table `bFromPlatform` when the platform already made this change, so it is not sent back; `bQuiet` to leave the staff feed alone.
---@return boolean bSuccess
---@return string|nil refusal
function moderation:Lift(entry, staff, reason, opts)
    if ( !istable(entry) ) then return false, "@admin.server.moderation.gone" end
    if ( ( tonumber(entry.removedAt) or 0 ) > 0 ) then return false, "@admin.server.moderation.alreadylifted" end

    opts = istable(opts) and opts or {}

    local staffID64, staffName = self:ResolveStaff(staff)
    local bWasActive = self:IsActive(entry)

    entry.removedBy = staffID64
    entry.removedAt = os.time()
    entry.data.removedByName = staffName
    entry.data.removedReason = self:CleanText(reason)

    if ( opts.bFromPlatform ) then
        entry.syncState = MARAUTH_MODERATION_SYNC_SYNCED
    elseif ( entry.syncState == MARAUTH_MODERATION_SYNC_SYNCED ) then
        entry.syncState = MARAUTH_MODERATION_SYNC_LIFTING
    end

    self:SaveRemoval(entry)
    self:Cache(entry)

    local targetName = entry.name != "" and entry.name or entry.steamID64

    if ( !opts.bQuiet ) then
        self:NotifyStaff(self:Describe(entry.kind, staffName, targetName, 0, entry.data.removedReason, true))
    end

    local notice = NOTICES[entry.kind]
    local target = player.GetBySteamID64(entry.steamID64)
    if ( notice and bWasActive and IsValid(target) ) then
        target:Notify(notice.lifted, MARAUTH_TYPE_SUCCESS, 8)
    end

    ProtectedCall(hook.Run, "OnModerationLifted", entry, staff)

    if ( !opts.bFromPlatform ) then
        self:PushEntry(entry)
    end

    self:Refresh(entry.steamID64)

    return true
end

--- Lifts every restriction of one kind on an account, from this server and from the platform alike. A ban goes to the ban service; a restriction the platform issued is revoked there, and only staff whose website role may manage moderation can do that.
---@realm server
---@param steamID64 string
---@param kind string
---@param staff? Player|string|table
---@param reason? string
---@param callback? fun(bSuccess: boolean, message: string) Told once everything has answered, including the platform.
function moderation:LiftKind(steamID64, kind, staff, reason, callback)
    callback = isfunction(callback) and callback or function() end

    if ( !self:IsRestriction(kind) ) then return callback(false, "@admin.server.moderation.lift.restrictionsonly") end

    local def = self:GetKind(kind)
    local bAllowed, refusal = self:CanTarget(staff, steamID64)
    if ( !bAllowed ) then return callback(false, refusal) end

    if ( kind == MARAUTH_MODERATION_KIND_BAN ) then
        local issuer = staff
        if ( !IsValid(staff) ) then
            issuer = self:ResolveStaff(staff)
        end

        if ( marauth.ban:Unban(MARAUTH_BAN_KIND_STEAMID, steamID64, issuer) == 0 ) then
            return callback(false, "@admin.server.moderation.lift.noban")
        end

        if ( IsValid(staff) ) then
            local _, staffName = self:ResolveStaff(staff)
            self:NotifyStaff(self:Describe(kind, staffName, self:GetKnownName(steamID64) or steamID64, 0, self:CleanText(reason), true))
        end

        return callback(true, marauth.language:Pack("admin.server.bans.lifted", self:GetKnownName(steamID64) or steamID64))
    end

    local targets = {}
    for _, entry in pairs(self.active[steamID64] or {}) do
        if ( entry.kind == kind ) then
            targets[#targets + 1] = entry
        end
    end

    local lifted = 0
    for i = 1, #targets do
        if ( self:Lift(targets[i], staff, reason, { bQuiet = lifted > 0 }) ) then
            lifted = lifted + 1
        end
    end

    local managed = {}
    for _, entry in pairs(self.managed[steamID64] or {}) do
        if ( entry.kind == kind and self:IsActive(entry) ) then
            managed[#managed + 1] = entry
        end
    end

    local name = self:GetKnownName(steamID64) or steamID64

    if ( #managed == 0 ) then
        local word = self.kindWords[kind] or def.name
        if ( lifted == 0 ) then return callback(false, marauth.language:Pack("admin.server.moderation.lift.none", name, word)) end

        return callback(true, marauth.language:Pack("admin.server.moderation.lift.done", name, word))
    end

    self:RevokeManaged(managed, staff, reason, function(bOk, message)
        if ( bOk ) then
            moderation:Refresh(steamID64)

            if ( lifted == 0 ) then
                local _, staffName = moderation:ResolveStaff(staff)
                moderation:NotifyStaff(moderation:Describe(kind, staffName, name, 0, moderation:CleanText(reason), true))
            end

            return callback(true, marauth.language:Pack("admin.server.moderation.lift.platform", name, moderation.kindWords[kind] or def.name))
        end

        if ( lifted > 0 ) then
            return callback(false, marauth.language:Pack("admin.server.moderation.lift.partial", moderation.kindWords[kind] or def.name, tostring(message)))
        end

        callback(false, message)
    end)
end

--- Strikes a warning, kick or note off a record, by uid.
---@realm server
---@param uid string
---@param staff Player
---@param reason string
---@param callback fun(bSuccess: boolean, message: string)
function moderation:Strike(uid, staff, reason, callback)
    self:FindEntry(uid, function(entry)
        if ( !entry ) then return callback(false, "@admin.server.moderation.gone") end
        if ( self:IsRestriction(entry.kind) ) then return callback(false, "@admin.server.moderation.strike.restriction") end

        local bAllowed, refusal = self:CanTarget(staff, entry.steamID64)
        if ( !bAllowed ) then return callback(false, refusal) end

        local bLifted, message = self:Lift(entry, staff, reason)
        if ( !bLifted ) then return callback(false, message) end

        callback(true, self:DescribeResult(entry.kind, entry.name != "" and entry.name or entry.steamID64, 0, true))
    end)
end

-- ---------------------------------------------------------------------------
-- Bans
-- ---------------------------------------------------------------------------

--- Writes the record for a ban the ban service just issued. Any ban still on the account's record is lifted first, because the ban service has just replaced it and the platform should hear that too. Only staff bans travel to the platform, where a ban is shared with Discord; an automated rule's ban stays on this server.
---@realm server
---@param ban table The ban service's entry.
---@param staff? Player|string
function moderation:MirrorBan(ban, staff)
    if ( ban.kind != MARAUTH_BAN_KIND_STEAMID or !marauth.util:IsSteamID64(ban.steamID64) ) then return end

    self:LiftBanMirrors(ban.steamID64, staff, "Replaced by a new ban", function()
        local entry = moderation:CreateEntry(MARAUTH_MODERATION_KIND_BAN, ban.steamID64, ban.name or "", 0, moderation:CleanText(ban.reason), staff)
        entry.issuedAt = ban.bannedAt
        entry.expires = ban.expires
        entry.data.duration = ban.expires > 0 and ( ban.expires - ban.bannedAt ) or 0
        entry.data.issuedByName = istable(ban.data) and ban.data.bannedByName or entry.data.issuedByName
        entry.data.banSource = ban.source

        if ( ban.source != MARAUTH_BAN_SOURCE_STAFF ) then
            entry.syncState = MARAUTH_MODERATION_SYNC_LOCAL
        end

        moderation:RememberName(ban.steamID64, ban.name)
        moderation:Store(entry)
        moderation:PushEntry(entry)

        if ( ban.source == MARAUTH_BAN_SOURCE_STAFF ) then
            moderation:Announce(MARAUTH_MODERATION_KIND_BAN, ban.name or "", entry.data.duration, entry.reason)
        end

        moderation:Refresh(ban.steamID64)
    end)
end

--- Lifts the ban records still standing on an account. Queries run in the order they were issued, so a record the platform lifted a moment earlier is already marked and is not lifted twice.
---@realm server
---@param steamID64 string
---@param staff? Player|string|table
---@param reason string
---@param callback? fun()
function moderation:LiftBanMirrors(steamID64, staff, reason, callback)
    self:Select(function(query)
        query:Where("steamID64", steamID64)
        query:Where("kind", MARAUTH_MODERATION_KIND_BAN)
        query:Where("removedAt", 0)
    end, 20, function(entries)
        for i = 1, #entries do
            moderation:Lift(entries[i], staff, reason, { bQuiet = true })
        end

        if ( isfunction(callback) ) then
            callback()
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

--- Loads every local restriction in force into the cache, and the platform's last snapshot from disk, then starts enforcing.
---@realm server
function moderation:Hydrate()
    self.hydrateAttempts = ( self.hydrateAttempts or 0 ) + 1

    local query = marauth.mysql:Select(marauth.database:Table("sanctions"))
    query:Where("removedAt", 0)
    query:WhereIn("kind", ENFORCED_KINDS)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[moderation] failed to load restrictions: " .. tostring(result))

            if ( moderation.hydrateAttempts < HYDRATE_MAX_ATTEMPTS ) then
                timer.Simple(HYDRATE_RETRY_DELAY, function() moderation:Hydrate() end)
            end

            return
        end

        moderation.active = {}

        local count = 0
        for i = 1, istable(result) and #result or 0 do
            local entry = moderation:RowToEntry(result[i])
            if ( entry and moderation:IsActive(entry) ) then
                moderation:Cache(entry)
                moderation:RememberName(entry.steamID64, entry.name)
                count = count + 1
            end
        end

        moderation:LoadManaged()

        moderation.bReady = true
        moderation.bOutboxDirty = true
        marauth.util:PrintSuccess("[moderation] hydrated " .. count .. " restrictions in force.")

        for _, client in player.Iterator() do
            moderation:SendState(client)
        end

        moderation:FlushOutbox()
    end)

    query:Execute()
end

--- Ends restrictions whose time is up, telling each player, and retries anything the platform has not confirmed.
---@realm server
function moderation:Sweep()
    for steamID64, entries in pairs(self.active) do
        for uid, entry in pairs(entries) do
            if ( self:IsActive(entry) ) then continue end

            entries[uid] = nil
            self:OnRestrictionEnded(entry)
        end

        if ( next(entries) == nil ) then
            self.active[steamID64] = nil
        end
    end

    for steamID64, entries in pairs(self.managed) do
        for id, entry in pairs(entries) do
            if ( self:IsActive(entry) ) then continue end

            entries[id] = nil
            self:OnRestrictionEnded(entry)
        end

        if ( next(entries) == nil ) then
            self.managed[steamID64] = nil
        end
    end

    if ( self.bOutboxDirty ) then
        self:FlushOutbox()
    end
end

--- Tells a player their restriction ran out, unless another of the same kind is still holding them.
---@realm server
---@param entry table
function moderation:OnRestrictionEnded(entry)
    local notice = NOTICES[entry.kind]
    local target = player.GetBySteamID64(entry.steamID64)

    if ( notice and IsValid(target) and !self:HasRestriction(entry.steamID64, entry.kind) ) then
        target:Notify(notice.ended, MARAUTH_TYPE_SUCCESS, 8)
    end

    self:Refresh(entry.steamID64)
end
