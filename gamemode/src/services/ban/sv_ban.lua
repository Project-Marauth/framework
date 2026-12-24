--- Server half of the ban service: the row table, the in-memory cache the connect gate answers from, and the mutators behind the commands and the panel.
---
--- The cache exists because `CheckPassword` has to answer synchronously - there is no player entity to stall and no way to await a query - so every decision is made against RAM that was hydrated once on `OnDatabaseTablesReady`.
---@realm server

local ban = marauth.ban

-- One row per ban, never deleted. Registered at include time, which the service loader runs before `marauth.database:Initialize`, so `SetupTables` picks it up on the same boot. Appending a column later is safe: `MigrateTable` issues the ALTER on the next start.
marauth.database.tables.bans = marauth.database.tables.bans or {
    key = "bans",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"kind",      "VARCHAR(16) NOT NULL DEFAULT 'steamid'"},
        {"target",    "VARCHAR(64) NOT NULL"},
        {"steamID64", "VARCHAR(20)"},
        {"name",      "VARCHAR(64)"},
        {"reason",    "VARCHAR(255)"},
        {"source",    "VARCHAR(32)"},
        {"incident",  "VARCHAR(32)"},
        {"bannedBy",  "VARCHAR(20)"},
        {"bannedAt",  "INT UNSIGNED"},
        {"expires",   "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"removedBy", "VARCHAR(20)"},
        {"removedAt", "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"data",      "TEXT"},
    },
}

-- Active bans only, keyed kind -> target. Lifted and lapsed rows are evicted and read back out of SQL on demand, so the gate never walks history to answer one connection.
ban.byKind = ban.byKind or {}

-- Active CIDR bans as a flat array. Exact addresses answer from `byKind` in constant time; ranges cannot, so they are walked separately and kept out of the hot path.
ban.ranges = ban.ranges or {}

-- Usergroup cache: steamID64 -> group, for every account holding something other than the default. The gate needs a player's group before their Player entity exists, and immunity has to hold at that point too. Kept here rather than borrowed from the access addon, because a framework service reaching up into an addon breaks the moment someone removes it.
ban.groups = ban.groups or {}

ban.bReady = ban.bReady or false

-- Hydrate attempts spent so far. A ban list that silently fails to load is non-enforcement nobody notices, so failure retries rather than giving up the way the access roster does.
ban.hydrateAttempts = ban.hydrateAttempts or 0

local HYDRATE_MAX_ATTEMPTS = 5
local HYDRATE_RETRY_DELAY = 10

-- ---------------------------------------------------------------------------
-- Address helpers
-- ---------------------------------------------------------------------------

--- Strips the port from an address. `Player:IPAddress` and the `CheckPassword` argument both arrive as `ip:port`, and the port is per-connection noise that would make every stored row unmatchable.
---@realm server
---@param address? string Address, with or without a port.
---@return string|nil ip Bare address, or nil when there was nothing usable in it.
function ban:NormalizeIP(address)
    if ( !isstring(address) or address == "" ) then return nil end

    return string.match(address, "^(%d+%.%d+%.%d+%.%d+)")
end

--- Packs a dotted address into the integer a range test compares against.
---@realm server
---@param ip? string Bare address.
---@return number|nil packed
local function packIP(ip)
    if ( !isstring(ip) ) then return nil end

    local a, b, c, d = string.match(ip, "^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if ( !a ) then return nil end

    a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if ( a > 255 or b > 255 or c > 255 or d > 255 ) then return nil end

    return ( a * 16777216 ) + ( b * 65536 ) + ( c * 256 ) + d
end

--- Whether an address falls inside a `x.x.x.x/n` range. Compares block indices rather than masking, because Lua numbers are doubles and a 32-bit mask built with `2^n` is exact only while it stays out of bitwise operators.
---@realm server
---@param ip string Bare address to test.
---@param range string CIDR notation.
---@return boolean bInside
local function matchCIDR(ip, range)
    local base, bits = string.match(range, "^(%d+%.%d+%.%d+%.%d+)/(%d+)$")
    if ( !base ) then return false end

    bits = tonumber(bits) or 32
    if ( bits <= 0 ) then return true end
    if ( bits > 32 ) then return false end

    local packedIP, packedBase = packIP(ip), packIP(base)
    if ( !packedIP or !packedBase ) then return false end

    local blockSize = 2 ^ ( 32 - bits )

    return math.floor(packedIP / blockSize) == math.floor(packedBase / blockSize)
end

--- Whether a value is a well-formed ban target for its kind, returning it normalised. Client-supplied device cookies reach a query through here, so the charset is closed rather than merely trimmed.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target any Candidate target.
---@return string|nil target The normalised target, or nil when it is not usable.
function ban:NormalizeTarget(kind, target)
    if ( !isstring(target) ) then return nil end

    target = string.Trim(target)
    if ( target == "" or #target > MARAUTH_BAN_TARGET_MAX ) then return nil end

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        return marauth.util:IsSteamID64(target) and target or nil
    end

    if ( kind == MARAUTH_BAN_KIND_IP ) then
        if ( !string.find(target, "/", 1, true) ) then return self:NormalizeIP(target) end

        local base, bits = string.match(target, "^(%d+%.%d+%.%d+%.%d+)/(%d+)$")
        if ( !packIP(base) ) then return nil end
        if ( ( tonumber(bits) or 33 ) > 32 ) then return nil end

        return target
    end

    return string.match(target, "^%x+$") and target or nil
end

-- ---------------------------------------------------------------------------
-- Immunity
-- ---------------------------------------------------------------------------

--- Whether an account can never be banned and always passes the gate. Deliberately shares the access gate's root list rather than declaring a second one: two recovery hatches means one of them is stale on the day it is needed.
---
--- Checked before `bReady`, exactly as the access gate does, so a database that never came up cannot lock an operator out of their own server.
---@realm server
---@param steamID64? string
---@return boolean bRoot
function ban:IsRoot(steamID64)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return false end
    if ( !istable(MARAUTH_CONFIG_ACCESS_ROOT) ) then return false end

    for i = 1, #MARAUTH_CONFIG_ACCESS_ROOT do
        if ( tostring(MARAUTH_CONFIG_ACCESS_ROOT[i]) == steamID64 ) then return true end
    end

    return false
end

--- Whether a usergroup carries ban immunity. Group-level rather than player-level on purpose: `CheckPassword` runs before a Player entity exists, so `client:HasPrivilege` is unavailable and the answer has to come from the group cached off the account.
---@realm server
---@param userGroup? string
---@return boolean bImmune
function ban:IsGroupImmune(userGroup)
    if ( !isstring(userGroup) or userGroup == "" ) then return false end

    local group = istable(marauth.usergroup) and marauth.usergroup:Get(userGroup) or nil
    if ( !istable(group) ) then return false end

    return group:HasPrivilege(MARAUTH_PRIV_BAN_IMMUNE)
end

--- Whether whoever issued a ban outranks the account they are aiming it at. Separate from `IsGroupImmune`, which answers whether anybody may ban the account at all; this answers whether *this* staff member may, which is the ordinary immunity question a ban has never asked.
---
--- Console and automated rules always pass, since neither has a usergroup to compare. An offline target is answered from the cached group rather than skipped, because "wait until they log off" would otherwise be the way around every immunity rule on the server.
---@realm server
---@param staff? Player|string Whoever issued the ban.
---@param steamID64 string Target account.
---@return boolean bAllowed
function ban:CanStaffBan(staff, steamID64)
    if ( !IsValid(staff) or !staff:IsPlayer() ) then return true end
    if ( !istable(marauth.usergroup) ) then return true end

    local target = player.GetBySteamID64(steamID64)
    if ( IsValid(target) ) then return staff:CanTarget(target) end

    return marauth.usergroup:CanTarget(staff:GetUserGroup(), self.groups[steamID64] or MARAUTH_USERGROUP_ID_USER, staff:HasPrivilege(MARAUTH_PRIV_IGNORE_IMMUNITY))
end

--- Updates the cached usergroup for one account, so a promotion or demotion takes effect on their next connect without a restart.
---@realm server
---@param steamID64 string
---@param userGroup? string
function ban:SetCachedGroup(steamID64, userGroup)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    if ( !isstring(userGroup) or userGroup == "" or userGroup == MARAUTH_USERGROUP_ID_USER ) then
        self.groups[steamID64] = nil
        return
    end

    self.groups[steamID64] = userGroup
end

-- ---------------------------------------------------------------------------
-- Cache
-- ---------------------------------------------------------------------------

--- Reads one database row into a cache entry. Every numeric column is coerced because SQLite hands them all back as strings, and `"0"` is truthy in Lua - a raw read of `removedAt` would mark every live ban as already lifted.
---@realm server
---@param row table
---@return table|nil entry
local function rowToEntry(row)
    if ( !istable(row) ) then return nil end

    local kind = isstring(row.kind) and row.kind or MARAUTH_BAN_KIND_STEAMID
    if ( !ban:IsValidKind(kind) ) then return nil end

    local target = isstring(row.target) and row.target or ""
    if ( target == "" ) then return nil end

    return {
        id        = tonumber(row.id) or 0,
        kind      = kind,
        target    = target,
        steamID64 = isstring(row.steamID64) and row.steamID64 or "",
        name      = isstring(row.name) and row.name or "",
        reason    = isstring(row.reason) and row.reason or "",
        source    = isstring(row.source) and row.source or MARAUTH_BAN_SOURCE_STAFF,
        incident  = isstring(row.incident) and row.incident or "",
        bannedBy  = isstring(row.bannedBy) and row.bannedBy or "CONSOLE",
        bannedAt  = tonumber(row.bannedAt) or 0,
        expires   = tonumber(row.expires) or 0,
        removedBy = isstring(row.removedBy) and row.removedBy or "",
        removedAt = tonumber(row.removedAt) or 0,
        data      = marauth.util:DecodeJSON(row.data, {}),
    }
end

--- Rebuilds the range array from the address bans currently cached. Cheap enough to redo on every mutation, and one source of truth beats keeping two containers in step.
---@realm server
local function rebuildRanges()
    ban.ranges = {}

    local addresses = ban.byKind[MARAUTH_BAN_KIND_IP]
    if ( !istable(addresses) ) then return end

    for target, entry in pairs(addresses) do
        if ( string.find(target, "/", 1, true) ) then
            ban.ranges[#ban.ranges + 1] = entry
        end
    end
end

--- Files an entry in the cache, or drops it back out when it is no longer active. Inactive rows are evicted rather than kept and filtered, so the gate never walks history.
---@realm server
---@param entry table
local function cacheEntry(entry)
    local bucket = ban.byKind[entry.kind]
    if ( !istable(bucket) ) then
        bucket = {}
        ban.byKind[entry.kind] = bucket
    end

    bucket[entry.target] = ban:IsEntryActive(entry) and entry or nil

    if ( entry.kind == MARAUTH_BAN_KIND_IP ) then
        rebuildRanges()
    end
end

--- The active ban on a target, if there is one.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target string
---@return table|nil entry
function ban:GetEntry(kind, target)
    local bucket = self.byKind[kind]
    if ( !istable(bucket) ) then return nil end

    return bucket[target]
end

--- Every active ban, newest first, as the array the panel renders.
---@realm server
---@return table entries
function ban:GetActive()
    local entries = {}

    for _, bucket in pairs(self.byKind) do
        for _, entry in pairs(bucket) do
            entries[#entries + 1] = entry
        end
    end

    table.sort(entries, function(a, b) return a.bannedAt > b.bannedAt end)

    return entries
end

-- ---------------------------------------------------------------------------
-- Hydration
-- ---------------------------------------------------------------------------

--- Loads every live ban and the elevated usergroups into memory, then opens the gate for business.
---
--- Selects the whole row rather than naming columns: `OnDatabaseTablesReady` fires once the CREATEs have been issued, not once they have completed, and `MigrateTable` runs its ALTERs from inside nested callbacks - so a column added on this very boot may not exist yet, and naming it would error the entire hydrate under MySQL.
---@realm server
function ban:Hydrate()
    self.hydrateAttempts = self.hydrateAttempts + 1

    local query = marauth.mysql:Select(marauth.database:Table("bans"))
    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[ban] failed to load the ban list: " .. tostring(result))

            if ( ban.hydrateAttempts >= HYDRATE_MAX_ATTEMPTS ) then
                marauth.util:PrintError("[ban] giving up after " .. ban.hydrateAttempts .. " attempts. The gate is open and nothing is being enforced.")
                return
            end

            timer.Simple(HYDRATE_RETRY_DELAY, function() ban:Hydrate() end)
            return
        end

        ban.byKind = {}
        ban.ranges = {}

        local count = 0
        if ( istable(result) ) then
            for i = 1, #result do
                local entry = rowToEntry(result[i])
                if ( entry and ban:IsEntryActive(entry) ) then
                    cacheEntry(entry)
                    count = count + 1
                end
            end
        end

        ban.bReady = true
        marauth.util:PrintSuccess("[ban] hydrated " .. count .. " active bans.")

        ban:EnforceOnline()
        ban:Broadcast()
    end)

    query:Execute()

    local groupQuery = marauth.mysql:Select(marauth.database:Table("players"))
    groupQuery:Select("steamID64")
    groupQuery:Select("userGroup")
    groupQuery:WhereNotEqual("userGroup", MARAUTH_USERGROUP_ID_USER)

    groupQuery:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[ban] failed to load usergroups: " .. tostring(result))
            return
        end

        if ( !istable(result) ) then return end

        for i = 1, #result do
            local row = result[i]
            if ( !marauth.util:IsSteamID64(row.steamID64) ) then continue end

            ban:SetCachedGroup(row.steamID64, row.userGroup)
        end
    end)

    groupQuery:Execute()
end

-- ---------------------------------------------------------------------------
-- Decisions
-- ---------------------------------------------------------------------------

--- Whether a target is currently banned.
---
--- Fails open on a cold cache, which is the opposite of the access gate and deliberate: a whitelist that has not loaded should refuse everyone, but a ban list that has not loaded must not lock the entire server out. `PlayerAuthed` re-runs this a moment later and catches anyone it let through.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target? string
---@return boolean bBanned
---@return table|nil entry The ban that matched.
function ban:Evaluate(kind, target)
    if ( !self:IsValidKind(kind) ) then return false end

    target = self:NormalizeTarget(kind, target)
    if ( !target ) then return false end

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        if ( self:IsRoot(target) ) then return false end
        if ( self:IsGroupImmune(self.groups[target]) ) then return false end
    end

    if ( !self.bReady ) then return false end

    local entry = self:GetEntry(kind, target)
    if ( self:IsEntryActive(entry) ) then return true, entry end

    if ( kind != MARAUTH_BAN_KIND_IP ) then return false end

    for i = 1, #self.ranges do
        local range = self.ranges[i]
        if ( self:IsEntryActive(range) and matchCIDR(target, range.target) ) then return true, range end
    end

    return false
end

--- Explains why a target would currently be let in, walking the same order `Evaluate` does. For `bancheck` alone: the gate never needs to know which rule admitted somebody, but whoever is asking "why is this account still getting in" always does.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target? string
---@return string reason Packed phrase that names the target and gives the verdict.
function ban:DescribeAllowance(kind, target)
    local normalised = self:NormalizeTarget(kind, target)
    if ( !normalised ) then return marauth.language:Pack("ban.allowance.unreadable", tostring(target), tostring(kind)) end

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        if ( self:IsRoot(normalised) ) then return marauth.language:Pack("ban.allowance.root", normalised) end
        if ( self:IsGroupImmune(self.groups[normalised]) ) then return marauth.language:Pack("ban.allowance.immune", normalised) end
    end

    if ( !self.bReady ) then return marauth.language:Pack("ban.allowance.unloaded", normalised) end

    local bBanned, entry = self:Evaluate(kind, normalised)
    if ( !bBanned ) then return marauth.language:Pack("ban.allowance.none", normalised) end

    return marauth.language:Pack("ban.allowance.banned", normalised, self:GetStaffName(entry), self:FormatExpiry(entry), entry.source)
end

-- ---------------------------------------------------------------------------
-- Mutators
-- ---------------------------------------------------------------------------

--- Resolves whoever issued an action into an id and a display name. Accepts a Player, a bare SteamID64 or nothing at all, so an automated rule and a console command reach the same columns as a staff member does.
---@realm server
---@param staff? Player|string
---@return string steamID64 The issuer's id, or `"CONSOLE"`.
---@return string name The issuer's name, or `"Console"`.
local function resolveStaff(staff)
    if ( marauth.util:IsValidPlayer(staff) ) then return staff:SteamID64(), staff:Nick() end
    if ( isstring(staff) and marauth.util:IsSteamID64(staff) ) then return staff, staff end

    return "CONSOLE", "Console"
end

--- Bans a target, replacing any ban already standing on it.
---
--- Refuses root accounts and immune groups outright rather than writing a row nothing will ever enforce, so a mistaken `ban` on an operator fails loudly instead of quietly doing nothing.
---
--- A ban already standing on the same target is superseded rather than deleted. Re-banning somebody whose ban was about to lapse is a decision worth being able to read back later, and removing the earlier row would quietly undo the point of keeping lifted bans as tombstones everywhere else.
---
--- Fires `OnBanIssued(entry, staff)` before the target is removed, so the ban is on record ahead of the kick it causes. A listener that fails cannot stop the ban being enforced. The entry can hold an address or a device cookie, so a listener that leaves the server has to pick fields rather than forward it.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target string The account, device cookie or address to ban.
---@param seconds? number Duration from now; 0 or nil for permanent.
---@param reason? string Human-readable reason, stored on the row and shown to the player.
---@param staff? Player|string Who issued it. Defaults to the console.
---@param opts? table Optional `source`, `incident`, `name`, `steamID64` and `data` to stamp on the row.
---@return boolean bSuccess
---@return table|string entry The stored entry, or an explanation of the refusal.
function ban:Ban(kind, target, seconds, reason, staff, opts)
    if ( !self:IsValidKind(kind) ) then return false, "@ban.kind.invalid" end

    local normalised = self:NormalizeTarget(kind, target)
    if ( !normalised ) then return false, marauth.language:Pack("ban.target.unreadable", kind) end

    if ( kind == MARAUTH_BAN_KIND_STEAMID ) then
        if ( self:IsRoot(normalised) ) then
            marauth.util:PrintWarning("[ban] refused to ban root account " .. normalised .. ".")
            return false, "@ban.refuse.root"
        end

        if ( self:IsGroupImmune(self.groups[normalised]) ) then
            return false, "@ban.refuse.immune"
        end

        if ( !self:CanStaffBan(staff, normalised) ) then
            return false, "@ban.refuse.outranks"
        end
    end

    opts = istable(opts) and opts or {}

    local staffID64, staffName = resolveStaff(staff)
    local duration = math.max(0, math.floor(tonumber(seconds) or 0))

    local data = istable(opts.data) and table.Copy(opts.data) or {}
    data.bannedByName = staffName

    local entry = {
        id        = 0,
        kind      = kind,
        target    = normalised,
        steamID64 = isstring(opts.steamID64) and opts.steamID64 or ( kind == MARAUTH_BAN_KIND_STEAMID and normalised or "" ),
        name      = string.sub(isstring(opts.name) and opts.name or "", 1, MARAUTH_BAN_NAME_MAX),
        reason    = string.sub(isstring(reason) and reason or "", 1, MARAUTH_BAN_REASON_MAX),
        source    = string.sub(isstring(opts.source) and opts.source or MARAUTH_BAN_SOURCE_STAFF, 1, MARAUTH_BAN_SOURCE_MAX),
        incident  = string.sub(isstring(opts.incident) and opts.incident or "", 1, MARAUTH_BAN_INCIDENT_MAX),
        bannedBy  = staffID64,
        bannedAt  = os.time(),
        expires   = duration > 0 and ( os.time() + duration ) or 0,
        removedBy = "",
        removedAt = 0,
        data      = data,
    }

    cacheEntry(entry)

    local tableName = marauth.database:Table("bans")

    local supersede = marauth.mysql:Update(tableName)
    supersede:Update("removedBy", staffID64)
    supersede:Update("removedAt", entry.bannedAt)
    supersede:Where("kind", entry.kind)
    supersede:Where("target", entry.target)
    supersede:Where("removedAt", 0)
    supersede:Execute()

    local query = marauth.mysql:Insert(tableName)
    query:Insert("kind", entry.kind)
    query:Insert("target", entry.target)
    query:Insert("steamID64", entry.steamID64)
    query:Insert("name", entry.name)
    query:Insert("reason", entry.reason)
    query:Insert("source", entry.source)
    query:Insert("incident", entry.incident)
    query:Insert("bannedBy", entry.bannedBy)
    query:Insert("bannedAt", entry.bannedAt)
    query:Insert("expires", entry.expires)
    query:Insert("removedAt", 0)
    query:Insert("data", util.TableToJSON(entry.data))

    query:Callback(function(result, status, lastInsertID)
        if ( status == false ) then
            marauth.util:PrintError("[ban] failed to store the ban on " .. entry.target .. ": " .. tostring(result))
            return
        end

        local stored = ban:GetEntry(entry.kind, entry.target)
        if ( istable(stored) and stored.id == 0 ) then
            stored.id = tonumber(lastInsertID) or 0
        end
    end)

    query:Execute()

    marauth.util:Print("[ban] " .. staffName .. " banned " .. entry.kind .. " " .. entry.target .. " (" .. ( duration > 0 and marauth.util:FormatDuration(duration) or "permanent" ) .. "): " .. entry.reason)

    if ( entry.steamID64 != "" ) then
        marauth.player:ReportSanction(entry.steamID64, "ban", entry.reason, staffID64, duration)
    end

    ProtectedCall(hook.Run, "OnBanIssued", entry, staff)

    self:Broadcast()
    self:EnforceOnline()

    return true, entry
end

--- Bans a connected player by account, stamping their name and address onto the row so the panel can show who it was without a lookup, then removes them.
---@realm server
---@param client Player The player to ban.
---@param seconds? number Duration from now; 0 or nil for permanent.
---@param reason? string Human-readable reason.
---@param staff? Player|string Who issued it.
---@param opts? table Optional `source`, `incident` and `data` to stamp on the row.
---@return boolean bSuccess
---@return table|string entry The stored entry, or an explanation of the refusal.
function ban:BanPlayer(client, seconds, reason, staff, opts)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, "@ban.player.gone" end

    opts = istable(opts) and opts or {}
    opts.name = client:Nick()

    local data = istable(opts.data) and opts.data or {}
    data.lastIP = self:NormalizeIP(client:IPAddress())
    opts.data = data

    return self:Ban(MARAUTH_BAN_KIND_STEAMID, client:SteamID64(), seconds, reason, staff, opts)
end

--- Lifts every active ban on a target, marking the rows rather than deleting them so the history survives for a repeat-offender rule to read. Fires `OnBanLifted(entry, staff)`.
---@realm server
---@param kind string One of the `MARAUTH_BAN_KIND_*` values.
---@param target string
---@param staff? Player|string Who lifted it.
---@return number removed How many rows were lifted.
function ban:Unban(kind, target, staff)
    if ( !self:IsValidKind(kind) ) then return 0 end

    local normalised = self:NormalizeTarget(kind, target)
    if ( !normalised ) then return 0 end

    local entry = self:GetEntry(kind, normalised)
    if ( !istable(entry) ) then return 0 end

    local staffID64, staffName = resolveStaff(staff)

    entry.removedBy = staffID64
    entry.removedAt = os.time()
    cacheEntry(entry)

    local query = marauth.mysql:Update(marauth.database:Table("bans"))
    query:Update("removedBy", staffID64)
    query:Update("removedAt", entry.removedAt)
    query:Where("kind", kind)
    query:Where("target", normalised)
    query:Where("removedAt", 0)
    query:Execute()

    marauth.util:Print("[ban] " .. staffName .. " lifted the ban on " .. kind .. " " .. normalised .. ".")

    if ( entry.steamID64 != "" ) then
        marauth.player:ReportSanction(entry.steamID64, "note", "Ban lifted: " .. entry.reason, staffID64, 0)
    end

    ProtectedCall(hook.Run, "OnBanLifted", entry, staff)

    self:Broadcast()

    return 1
end

--- Lifts every active ban a given source issued, optionally only those newer than a cutoff. This is the recovery hatch for an automated rule that went wrong: without it, undoing a bad detection run is hundreds of manual unbans. Fires `OnBansLiftedBySource(source, removed, staff)`.
---@realm server
---@param source string The `source` stamp to lift, e.g. `"anticheat.alt"`.
---@param since? number Only lift bans issued at or after this unix time. Nil lifts all of them.
---@param staff? Player|string Who lifted them.
---@return number removed How many rows were lifted.
function ban:UnbanBySource(source, since, staff)
    if ( !isstring(source) or source == "" ) then return 0 end

    since = math.max(0, math.floor(tonumber(since) or 0))

    local staffID64, staffName = resolveStaff(staff)
    local removedAt = os.time()
    local removed = 0

    for _, bucket in pairs(self.byKind) do
        for _, entry in pairs(bucket) do
            if ( entry.source != source ) then continue end
            if ( entry.bannedAt < since ) then continue end

            entry.removedBy = staffID64
            entry.removedAt = removedAt
            removed = removed + 1
        end
    end

    if ( removed == 0 ) then return 0 end

    for _, bucket in pairs(self.byKind) do
        for target, entry in pairs(bucket) do
            if ( !self:IsEntryActive(entry) ) then
                bucket[target] = nil
            end
        end
    end

    rebuildRanges()

    local query = marauth.mysql:Update(marauth.database:Table("bans"))
    query:Update("removedBy", staffID64)
    query:Update("removedAt", removedAt)
    query:Where("source", source)
    query:Where("removedAt", 0)
    query:WhereGTE("bannedAt", since)
    query:Execute()

    marauth.util:PrintWarning("[ban] " .. staffName .. " lifted " .. removed .. " bans from source \"" .. source .. "\".")

    ProtectedCall(hook.Run, "OnBansLiftedBySource", source, removed, staff)

    self:Broadcast()

    return removed
end

--- Reads every ban ever recorded against an account, lifted and lapsed included, and hands it to a callback. Read straight from SQL rather than the cache, which only ever holds live rows.
---@realm server
---@param steamID64 string
---@param callback fun(entries: table) Receives the rows newest first, or an empty array.
function ban:GetHistory(steamID64, callback)
    if ( !marauth.util:IsSteamID64(steamID64) or !isfunction(callback) ) then return end

    local query = marauth.mysql:Select(marauth.database:Table("bans"))
    query:Where("steamID64", steamID64)
    query:OrderByDesc("bannedAt")

    query:Callback(function(result, status)
        if ( status == false or !istable(result) ) then
            callback({})
            return
        end

        local entries = {}
        for i = 1, #result do
            local entry = rowToEntry(result[i])
            if ( entry ) then
                entries[#entries + 1] = entry
            end
        end

        callback(entries)
    end)

    query:Execute()
end

-- ---------------------------------------------------------------------------
-- Enforcement
-- ---------------------------------------------------------------------------

--- Removes a connected player if anything about them is banned, checking their account first and then the address they came in on.
---@realm server
---@param client Player
---@return boolean bKicked
function ban:KickIfBlocked(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( client:IsBot() or client:IsListenServerHost() ) then return false end

    local steamID64 = client:SteamID64()
    self:SetCachedGroup(steamID64, client:GetUserGroup())

    local bBanned, entry = self:Evaluate(MARAUTH_BAN_KIND_STEAMID, steamID64)
    if ( !bBanned ) then
        bBanned, entry = self:Evaluate(MARAUTH_BAN_KIND_IP, client:IPAddress())
    end

    if ( !bBanned ) then return false end

    local message = self:GetMessage(self:GetKindReason(entry.kind), entry)
    marauth.util:Print("[ban] kicked " .. client:Nick() .. " (" .. steamID64 .. "): " .. entry.reason)

    client:Kick(message, "ban")

    return true
end

--- Sweeps every connected player against the ban list. Run after a hydrate and after any mutation, so a ban issued while its target is online takes effect without waiting for them to reconnect.
---@realm server
---@return number kicked
function ban:EnforceOnline()
    local kicked = 0

    for _, client in player.Iterator() do
        if ( self:KickIfBlocked(client) ) then
            kicked = kicked + 1
        end
    end

    return kicked
end

--- Drops lapsed bans out of the cache. Rows are left in the database as history; only the live view is pruned.
---@realm server
---@return number pruned
function ban:PruneExpired()
    local pruned = 0

    for _, bucket in pairs(self.byKind) do
        for target, entry in pairs(bucket) do
            if ( !self:IsEntryActive(entry) ) then
                bucket[target] = nil
                pruned = pruned + 1
            end
        end
    end

    if ( pruned > 0 ) then
        rebuildRanges()
        self:Broadcast()
    end

    return pruned
end

--- One maintenance pass: prunes what has lapsed, then removes anyone online who is still banned.
---@realm server
function ban:Sweep()
    if ( !self.bReady ) then return end

    self:PruneExpired()
    self:EnforceOnline()
end

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------

--- Sends the live ban list to one staff member.
---@realm server
---@param client Player
function ban:SendTo(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local payload = {
        bReady = self.bReady,
        active = self:GetActive(),
    }

    local packed = sfs.encode(payload)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.ban.sync")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end

--- Pushes the live ban list to everyone currently allowed to see it.
---@realm server
function ban:Broadcast()
    local targets = {}

    for _, target in player.Iterator() do
        if ( target:HasPrivilege(MARAUTH_PRIV_BAN_VIEW) ) then
            targets[#targets + 1] = target
        end
    end

    if ( #targets == 0 ) then return end

    local payload = {
        bReady = self.bReady,
        active = self:GetActive(),
    }

    local packed = sfs.encode(payload)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.ban.sync")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(targets)
end
