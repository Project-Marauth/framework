--- What the Records section reads: one person's profile and record from this server, the platform's own record of them when it can be reached, a search over everyone who has ever joined, and the directory the section opens on (who is under a restriction now, and who was sanctioned recently).
---@realm server

local moderation = marauth.admin.moderation

--- Characters listed on one profile, most recently played first.
local CHARACTER_LIMIT = 20

--- People one search returns.
local SEARCH_LIMIT = 25

--- Records the directory reads to find who was sanctioned recently.
local RECENT_LIMIT = 60

--- Longest reason sent to a client in a list, so a profile with a long history still fits one message.
local LIST_REASON_MAX = 300

--- Reads a column as a number, since SQLite returns every column as a string.
---@realm server
---@param value any
---@return number number
local function toNumber(value)
    return tonumber(value) or 0
end

--- One record as the panel needs it.
---@realm server
---@param entry table
---@return table record
function moderation:PackRecord(entry)
    local data = istable(entry.data) and entry.data or {}

    return {
        uid = entry.uid,
        kind = entry.kind,
        reason = string.sub(entry.reason or "", 1, LIST_REASON_MAX),
        issuedAt = toNumber(entry.issuedAt),
        expires = toNumber(entry.expires),
        duration = toNumber(data.duration),
        issuedBy = entry.issuedBy,
        issuedByName = data.issuedByName or entry.issuedBy,
        removedAt = toNumber(entry.removedAt),
        removedByName = data.removedByName or entry.removedBy,
        removedReason = data.removedReason or "",
        platformID = entry.platformID or "",
        syncState = entry.syncState or MARAUTH_MODERATION_SYNC_LOCAL,
        source = entry.bManaged and ( data.source or "panel" ) or "game",
        bManaged = entry.bManaged == true,
        bSeen = data.seenAt != nil,
    }
end

--- A ban from the ban service's history that has no record of its own, because it was issued before records were kept, read as one.
---@realm server
---@param ban table
---@return table record
local function packLegacyBan(ban)
    return {
        uid = "ban:" .. tostring(ban.id),
        kind = MARAUTH_MODERATION_KIND_BAN,
        reason = string.sub(ban.reason or "", 1, LIST_REASON_MAX),
        issuedAt = ban.bannedAt,
        expires = ban.expires,
        duration = ban.expires > 0 and ( ban.expires - ban.bannedAt ) or 0,
        issuedBy = ban.bannedBy,
        issuedByName = marauth.ban:GetStaffName(ban),
        removedAt = ban.removedAt,
        removedByName = ban.removedBy,
        removedReason = "",
        platformID = "",
        syncState = MARAUTH_MODERATION_SYNC_LOCAL,
        source = ban.source == MARAUTH_BAN_SOURCE_STAFF and "game" or ban.source,
        bManaged = false,
    }
end

--- Assembles one person's profile and record from this server: their account row, their characters, every record, and bans older than the records. Four reads, answered together.
---@realm server
---@param steamID64 string
---@param callback fun(profile: table)
function moderation:BuildProfile(steamID64, callback)
    local online = player.GetBySteamID64(steamID64)
    local profile = {
        steamID64 = steamID64,
        name = self:GetKnownName(steamID64) or "",
        bOnline = IsValid(online),
        characters = {},
        records = {},
        standing = self:PackStanding(steamID64),
    }

    if ( IsValid(online) ) then
        profile.online = {
            characterName = online:GetName(),
            userGroup = online:GetUserGroup(),
            session = math.floor(online:TimeConnected()),
        }
    end

    for _, entry in pairs(self.managed[steamID64] or {}) do
        profile.records[#profile.records + 1] = self:PackRecord(entry)
    end

    local remaining = 4
    local bans = {}

    local function finish()
        remaining = remaining - 1
        if ( remaining > 0 ) then return end

        local mirrored = {}
        for i = 1, #profile.records do
            local record = profile.records[i]
            if ( record.kind == MARAUTH_MODERATION_KIND_BAN ) then
                mirrored[record.issuedAt] = true
            end
        end

        for i = 1, #bans do
            if ( !mirrored[bans[i].bannedAt] ) then
                profile.records[#profile.records + 1] = packLegacyBan(bans[i])
            end
        end

        table.sort(profile.records, function(a, b) return a.issuedAt > b.issuedAt end)

        callback(profile)
    end

    local playerQuery = marauth.mysql:Select(marauth.database:Table("players"))
    playerQuery:Where("steamID64", steamID64)
    playerQuery:Limit(1)

    playerQuery:Callback(function(result, status)
        local row = status != false and istable(result) and result[1] or nil

        if ( istable(row) ) then
            profile.account = {
                name = isstring(row.name) and row.name or "",
                userGroup = isstring(row.userGroup) and row.userGroup or MARAUTH_USERGROUP_ID_USER,
                firstJoin = toNumber(row.firstJoin),
                lastJoin = toNumber(row.lastJoin),
            }

            if ( profile.name == "" ) then
                profile.name = profile.account.name
            end

            moderation:RememberName(steamID64, profile.account.name)
        end

        finish()
    end)

    playerQuery:Execute()

    local characterQuery = marauth.mysql:Select(marauth.database:Table("characters"))
    characterQuery:Select("id")
    characterQuery:Select("name")
    characterQuery:Select("createTime")
    characterQuery:Select("lastUse")
    characterQuery:Select("playTime")
    characterQuery:Where("steamID64", steamID64)
    characterQuery:OrderByDesc("lastUse")
    characterQuery:Limit(CHARACTER_LIMIT)

    characterQuery:Callback(function(result, status)
        for i = 1, ( status != false and istable(result) ) and #result or 0 do
            local row = result[i]

            profile.characters[#profile.characters + 1] = {
                id = toNumber(row.id),
                name = isstring(row.name) and row.name or "",
                createTime = toNumber(row.createTime),
                lastUse = toNumber(row.lastUse),
                playTime = toNumber(row.playTime),
            }
        end

        finish()
    end)

    characterQuery:Execute()

    local limit = math.Clamp(math.floor(tonumber(MARAUTH_CONFIG_MODERATION_RECORD_LIMIT) or 100), 10, 200)

    self:Select(function(query)
        query:Where("steamID64", steamID64)
    end, limit, function(entries)
        for i = 1, #entries do
            profile.records[#profile.records + 1] = moderation:PackRecord(moderation:Canonical(entries[i]))
        end

        finish()
    end)

    if ( istable(marauth.ban) and isfunction(marauth.ban.GetHistory) ) then
        marauth.ban:GetHistory(steamID64, function(entries)
            bans = entries
            finish()
        end)
    else
        finish()
    end
end

--- Milliseconds from the platform as unix seconds, 0 for none.
---@realm server
---@param milliseconds any
---@return number seconds
local function toSeconds(milliseconds)
    return math.floor(( tonumber(milliseconds) or 0 ) / 1000)
end

--- Reads the platform's answer to a profile request into what the panel shows, bounding every string on the way.
---@realm server
---@param data table
---@return table platform
function moderation:ReadPlatformProfile(data)
    local person = istable(data.person) and data.person or {}
    local totals = istable(data.totals) and data.totals or {}
    local platform = {
        person = {
            name = self:CleanText(person.name, MARAUTH_MODERATION_NAME_MAX),
            discordId = isstring(person.discordId) and string.sub(person.discordId, 1, 24) or "",
            discordName = self:CleanText(person.discordName, MARAUTH_MODERATION_NAME_MAX),
            joinedAt = toSeconds(person.joinedAt),
            role = self:CleanText(person.role, 32),
            bLinked = person.linked == true,
        },
        totals = {
            warnings = math.floor(tonumber(totals.warnings) or 0),
            points = math.floor(tonumber(totals.points) or 0),
        },
        playtime = istable(data.playtime) and {
            seconds = math.floor(( tonumber(data.playtime.totalMs) or 0 ) / 1000),
            sessions = math.floor(tonumber(data.playtime.sessions) or 0),
        } or nil,
        access = isstring(data.access) and data.access or "view",
        dossierUrl = isstring(data.dossierUrl) and string.sub(data.dossierUrl, 1, 300) or "",
        profileUrl = isstring(data.profileUrl) and string.sub(data.profileUrl, 1, 300) or "",
        records = {},
    }

    local records = istable(data.records) and data.records or {}

    for i = 1, math.min(#records, 200) do
        local raw = records[i]
        if ( !istable(raw) or !isstring(raw.id) or !self:IsValidKind(raw.type) ) then continue end

        platform.records[#platform.records + 1] = {
            platformID = string.sub(raw.id, 1, 40),
            ref = isstring(raw.ref) and string.sub(raw.ref, 1, 32) or "",
            kind = raw.type,
            reason = string.sub(self:CleanText(raw.reason), 1, LIST_REASON_MAX),
            issuedAt = toSeconds(raw.createdAt),
            expires = toSeconds(raw.expiresAt),
            issuedByName = self:CleanText(raw.issuedByName, MARAUTH_MODERATION_NAME_MAX),
            status = isstring(raw.status) and raw.status or MARAUTH_MODERATION_STATUS_RECORDED,
            source = isstring(raw.source) and string.sub(raw.source, 1, 16) or "panel",
            points = math.floor(tonumber(raw.points) or 0),
            bPublic = raw.isPublic == true,
            appeals = math.floor(tonumber(raw.appeals) or 0),
            bOpenAppeal = raw.openAppeal == true,
        }
    end

    return platform
end

--- Finds accounts by any spelling of their id, a profile link, their Steam name or the name of any of their characters.
---@realm server
---@param text string
---@param callback fun(people: table)
function moderation:Search(text, callback)
    text = self:CleanText(text, 64)

    local steamID64 = nil
    if ( istable(marauth.admin.access) and isfunction(marauth.admin.access.NormalizeInput) ) then
        steamID64 = marauth.admin.access:NormalizeInput(text)
    end

    steamID64 = marauth.util:IsSteamID64(steamID64) and steamID64 or marauth.util:ParseSteamID(text)

    if ( steamID64 ) then
        return self:ReadPeople({ steamID64 }, {}, function(people)
            if ( #people == 0 ) then
                people[1] = { steamID64 = steamID64, name = moderation:GetKnownName(steamID64) or "", bUnknown = true }
            end

            callback(people)
        end)
    end

    if ( #text < 2 ) then return callback({}) end

    local ids = {}
    local aliases = {}
    local remaining = 2

    local function finish()
        remaining = remaining - 1
        if ( remaining > 0 ) then return end

        moderation:ReadPeople(ids, aliases, callback)
    end

    local playerQuery = marauth.mysql:Select(marauth.database:Table("players"))
    playerQuery:Select("steamID64")
    playerQuery:WhereLike("name", text)
    playerQuery:OrderByDesc("lastJoin")
    playerQuery:Limit(SEARCH_LIMIT)

    playerQuery:Callback(function(result, status)
        for i = 1, ( status != false and istable(result) ) and #result or 0 do
            if ( marauth.util:IsSteamID64(result[i].steamID64) ) then
                ids[#ids + 1] = result[i].steamID64
            end
        end

        finish()
    end)

    playerQuery:Execute()

    local characterQuery = marauth.mysql:Select(marauth.database:Table("characters"))
    characterQuery:Select("steamID64")
    characterQuery:Select("name")
    characterQuery:WhereLike("name", text)
    characterQuery:OrderByDesc("lastUse")
    characterQuery:Limit(SEARCH_LIMIT)

    characterQuery:Callback(function(result, status)
        for i = 1, ( status != false and istable(result) ) and #result or 0 do
            local row = result[i]
            if ( !marauth.util:IsSteamID64(row.steamID64) ) then continue end

            ids[#ids + 1] = row.steamID64
            aliases[row.steamID64] = aliases[row.steamID64] or row.name
        end

        finish()
    end)

    characterQuery:Execute()
end

--- Reads the account rows for a set of ids into the people a search returns, each with the restrictions they are under.
---@realm server
---@param ids table SteamID64s, duplicates allowed.
---@param aliases table SteamID64 -> the character name that matched.
---@param callback fun(people: table)
function moderation:ReadPeople(ids, aliases, callback)
    local unique = {}
    local seen = {}

    for i = 1, #ids do
        if ( seen[ids[i]] ) then continue end

        seen[ids[i]] = true
        unique[#unique + 1] = ids[i]

        if ( #unique >= SEARCH_LIMIT ) then break end
    end

    if ( #unique == 0 ) then return callback({}) end

    local query = marauth.mysql:Select(marauth.database:Table("players"))
    query:Select("steamID64")
    query:Select("name")
    query:Select("userGroup")
    query:Select("lastJoin")
    query:WhereIn("steamID64", unique)

    query:Callback(function(result, status)
        local people = {}

        for i = 1, ( status != false and istable(result) ) and #result or 0 do
            local row = result[i]
            if ( !marauth.util:IsSteamID64(row.steamID64) ) then continue end

            moderation:RememberName(row.steamID64, row.name)

            people[#people + 1] = {
                steamID64 = row.steamID64,
                name = isstring(row.name) and row.name or "",
                userGroup = isstring(row.userGroup) and row.userGroup or MARAUTH_USERGROUP_ID_USER,
                lastJoin = toNumber(row.lastJoin),
                alias = aliases[row.steamID64],
                standing = moderation:PackStanding(row.steamID64),
            }
        end

        table.sort(people, function(a, b) return a.lastJoin > b.lastJoin end)

        callback(people)
    end)

    query:Execute()
end

--- The people the Records section opens on: everyone under a restriction right now, and everyone sanctioned recently, newest first.
---@realm server
---@param callback fun(directory: table)
function moderation:BuildDirectory(callback)
    local restricted = {}
    local seen = {}

    local function addRestricted(steamID64, name)
        if ( seen[steamID64] or !marauth.util:IsSteamID64(steamID64) ) then return end

        seen[steamID64] = true
        restricted[#restricted + 1] = {
            steamID64 = steamID64,
            name = name or self:GetKnownName(steamID64) or "",
            standing = self:PackStanding(steamID64),
        }
    end

    for steamID64 in pairs(self.active) do
        addRestricted(steamID64)
    end

    for steamID64 in pairs(self.managed) do
        addRestricted(steamID64)
    end

    if ( istable(marauth.ban) and isfunction(marauth.ban.GetActive) ) then
        local bans = marauth.ban:GetActive()

        for i = 1, #bans do
            if ( bans[i].kind == MARAUTH_BAN_KIND_STEAMID ) then
                addRestricted(bans[i].steamID64, bans[i].name != "" and bans[i].name or nil)
            end
        end
    end

    for _, client in player.Iterator() do
        if ( !IsValid(client) or client:IsBot() ) then continue end

        local standing = self:PackStanding(client:SteamID64())
        if ( next(standing) != nil ) then
            addRestricted(client:SteamID64(), client:SteamName())
        end
    end

    self:Select(function() end, RECENT_LIMIT, function(entries)
        local recent = {}
        local recentSeen = {}

        for i = 1, #entries do
            local entry = entries[i]
            if ( recentSeen[entry.steamID64] ) then continue end

            recentSeen[entry.steamID64] = true
            moderation:RememberName(entry.steamID64, entry.name)

            recent[#recent + 1] = {
                steamID64 = entry.steamID64,
                name = entry.name != "" and entry.name or ( moderation:GetKnownName(entry.steamID64) or "" ),
                lastKind = entry.kind,
                lastAt = entry.issuedAt,
                standing = moderation:PackStanding(entry.steamID64),
            }
        end

        callback({
            restricted = restricted,
            recent = recent,
            bPlatform = moderation:IsPlatformAvailable(),
        })
    end)
end
