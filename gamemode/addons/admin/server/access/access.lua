--- Server half of the access gate: the roster table, the in-memory cache the connect gate answers from, and the mutators behind the commands and the panel.
---
--- The cache exists because `CheckPassword` has to answer synchronously - there is no player entity to stall and no way to await a query - so every decision is made against RAM that was hydrated once on `OnDatabaseTablesReady`.
---@realm server

local access = marauth.admin.access

-- One row per (SteamID64, kind) pair. Registered at addon load, which `GM:Initialize` runs before `marauth.database:Initialize`, so `SetupTables` picks it up on the same boot. Appending a column later is safe: `MigrateTable` issues the ALTER on the next start.
marauth.database.tables.access = marauth.database.tables.access or {
    key = "access",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"type",      "VARCHAR(16) NOT NULL DEFAULT 'allow'"},
        {"name",      "VARCHAR(64)"},
        {"reason",    "VARCHAR(255)"},
        {"addedBy",   "VARCHAR(20)"},
        {"addedAt",   "INT UNSIGNED"},
        {"expires",   "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"data",      "TEXT"},
    },
}

-- Roster cache: steamID64 -> { allow = entry, deny = entry }. Populated by `Hydrate`, kept in step by the mutators, and never read before `bReady`.
access.entries = access.entries or {}

-- Usergroup cache: steamID64 -> group, for every account holding something other than the default. The gate needs a player's group before their Player entity exists, which is what the `userGroup` column mirror in the player service keeps truthful. Every non-default group is cached rather than only the elevated ones, because `MARAUTH_PRIV_ACCESS_BYPASS` can be granted to a group that is not staff at all, and a group filtered out here would never get the chance to answer.
access.groups = access.groups or {}

access.bReady = access.bReady or false

--- Whether a usergroup is elevated enough to bypass the gate. Asks the usergroup registry first so a custom staff rank is recognised without anyone touching this file, and falls back to the legacy config view for the window before the registry has hydrated.
---@realm server
---@param userGroup? string
---@return boolean bElevated
function access:IsElevatedGroup(userGroup)
    if ( !isstring(userGroup) or userGroup == "" ) then return false end

    local group = istable(marauth.usergroup) and marauth.usergroup:Get(userGroup) or nil
    if ( istable(group) ) then return group:IsStaff() end

    if ( userGroup == "admin" or userGroup == "superadmin" ) then return true end

    local definition = istable(MARAUTH_CONFIG_USERGROUPS) and MARAUTH_CONFIG_USERGROUPS[userGroup] or nil
    if ( !istable(definition) ) then return false end

    return ( tonumber(definition.rank) or 0 ) >= ( tonumber(MARAUTH_CONFIG_USERGROUP_STAFF_IMMUNITY) or 50 )
end

--- Whether a usergroup may connect to a closed server without being on the roster. The registry answers through `MARAUTH_PRIV_ACCESS_BYPASS`, which is declared at `admin` level and so is held by every admin-rooted group unless one explicitly denies it, and can be granted outright to a group that is not staff.
---
--- Group-level rather than player-level on purpose: `CheckPassword` runs before a Player entity exists, so `client:HasPrivilege` is not available and the answer has to come from the group name cached off the account. Falls back to the coarse staff test only for a group the registry does not know, which is the window before it hydrates and the case of a group assigned by a third-party admin mod.
---@realm server
---@param userGroup? string
---@return boolean bBypass
function access:CanGroupBypass(userGroup)
    if ( !isstring(userGroup) or userGroup == "" ) then return false end

    local group = istable(marauth.usergroup) and marauth.usergroup:Get(userGroup) or nil
    if ( istable(group) ) then return group:HasPrivilege(MARAUTH_PRIV_ACCESS_BYPASS) end

    return self:IsElevatedGroup(userGroup)
end

-- ---------------------------------------------------------------------------
-- Enforcement state
-- ---------------------------------------------------------------------------
-- The on/off switch lives in a small JSON file rather than in SQL, and is read synchronously at include time. That is deliberate: `IsEnforcing` has to answer correctly while the database is still connecting, which is exactly the window where a SQL-backed flag would be unavailable and the gate would have to guess.

local STATE_PATH = marauth.util:BuildDataPath("admin_access", { scope = "project" })

--- Reads the persisted enforcement flag, seeding from `MARAUTH_CONFIG_ACCESS_ENFORCE` the first time the server runs with no state file.
---@realm server
function access:LoadState()
    local state = marauth.util:ReadJSON(STATE_PATH)

    if ( istable(state) and state.bEnforce != nil ) then
        self.bEnforce = state.bEnforce == true
        return
    end

    self.bEnforce = MARAUTH_CONFIG_ACCESS_ENFORCE == true
end

--- Writes the enforcement flag back to disk.
---@realm server
function access:SaveState()
    marauth.util:WriteJSON(STATE_PATH, { bEnforce = self.bEnforce == true })
end

--- Whether the gate is currently closed.
---@realm server
---@return boolean bEnforcing
function access:IsEnforcing()
    return self.bEnforce == true
end

--- Opens or closes the server, persisting the choice so it survives a restart, and fires `OnServerSettingChanged("access.enforce", value, previous, staff)` when the state moved.
---@realm server
---@param bEnforce boolean
---@param staff? Player Staff member responsible, or nil for the console.
---@return boolean bEnforcing The state actually in effect afterwards.
---@return number kicked How many connected players were removed by closing the server. Always 0 when opening it.
function access:SetEnforcing(bEnforce, staff)
    local bPrevious = self.bEnforce == true

    self.bEnforce = bEnforce == true
    self:SaveState()
    self:Broadcast()

    marauth.util:Print("[access] enforcement " .. ( self.bEnforce and "enabled - the server is closed." or "disabled - the server is open." ))

    if ( self.bEnforce != bPrevious ) then
        hook.Run("OnServerSettingChanged", "access.enforce", self.bEnforce, bPrevious, staff)
    end

    local kicked = self.bEnforce and self:EnforceOnline() or 0

    return self.bEnforce, kicked
end

access:LoadState()

-- ---------------------------------------------------------------------------
-- Hydration
-- ---------------------------------------------------------------------------

--- Stores a row in the cache under its SteamID64 and kind.
---@realm server
---@param entry table
local function cacheEntry(entry)
    local bucket = access.entries[entry.steamID64]
    if ( !istable(bucket) ) then
        bucket = {}
        access.entries[entry.steamID64] = bucket
    end

    bucket[entry.type] = entry
end

--- Turns a raw database row into the shape the rest of the gate works with, coercing the numeric columns that come back as strings under SQLite.
---@realm server
---@param row table
---@return table|nil entry
local function rowToEntry(row)
    if ( !istable(row) or !access:IsSteamID64(row.steamID64) ) then return nil end

    local entryType = row.type == MARAUTH_ACCESS_TYPE_DENY and MARAUTH_ACCESS_TYPE_DENY or MARAUTH_ACCESS_TYPE_ALLOW

    return {
        id        = tonumber(row.id) or 0,
        steamID64 = row.steamID64,
        type      = entryType,
        name      = isstring(row.name) and row.name or "",
        reason    = isstring(row.reason) and row.reason or "",
        addedBy   = isstring(row.addedBy) and row.addedBy or "",
        addedAt   = tonumber(row.addedAt) or 0,
        expires   = tonumber(row.expires) or 0,
        data      = marauth.util:DecodeJSON(row.data, {}),
    }
end

--- Loads the roster and the elevated usergroups into memory, then opens the gate for business. Until this completes `bReady` is false and the gate rejects with `NOT_READY` rather than guessing.
---@realm server
function access:Hydrate()
    self.entries = {}
    self.groups = {}

    local query = marauth.mysql:Select(marauth.database:Table("access"))
    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[access] failed to load the roster: " .. tostring(result))
            return
        end

        local count = 0
        if ( istable(result) ) then
            for i = 1, #result do
                local entry = rowToEntry(result[i])
                if ( entry ) then
                    cacheEntry(entry)
                    count = count + 1
                end
            end
        end

        self.bReady = true
        marauth.util:PrintSuccess("[access] hydrated " .. count .. " entries. Enforcement is " .. ( self:IsEnforcing() and "ON" or "OFF" ) .. ".")

        self:Broadcast()
    end)

    query:Execute()

    local groupQuery = marauth.mysql:Select(marauth.database:Table("players"))
    groupQuery:Select("steamID64")
    groupQuery:Select("userGroup")
    groupQuery:WhereNotEqual("userGroup", MARAUTH_USERGROUP_ID_USER)

    groupQuery:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[access] failed to load usergroups: " .. tostring(result))
            return
        end

        if ( !istable(result) ) then return end

        for i = 1, #result do
            local row = result[i]
            if ( !self:IsSteamID64(row.steamID64) or !isstring(row.userGroup) or row.userGroup == "" ) then continue end

            self.groups[row.steamID64] = row.userGroup
        end
    end)

    groupQuery:Execute()
end

--- Updates the cached usergroup for one player, so a promotion or demotion takes effect on their next connect without a restart. Stores whatever the group is rather than judging it here, because whether it may bypass the gate is a question `CanGroupBypass` answers at decision time against a registry that may have been edited since.
---@realm server
---@param steamID64 string
---@param userGroup string
function access:SetCachedGroup(steamID64, userGroup)
    if ( !self:IsSteamID64(steamID64) ) then return end

    if ( !isstring(userGroup) or userGroup == "" or userGroup == MARAUTH_USERGROUP_ID_USER ) then
        self.groups[steamID64] = nil
        return
    end

    self.groups[steamID64] = userGroup
end

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------

--- Returns the cached entry of a given kind for a SteamID, whether or not it has lapsed.
---@realm server
---@param steamID64 string
---@param entryType string One of the `MARAUTH_ACCESS_TYPE_*` constants.
---@return table|nil entry
function access:GetEntry(steamID64, entryType)
    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return nil end

    return bucket[entryType]
end

--- Whether a SteamID64 is on the configured root list.
---@realm server
---@param steamID64 string
---@return boolean bRoot
function access:IsRoot(steamID64)
    if ( !istable(MARAUTH_CONFIG_ACCESS_ROOT) ) then return false end

    for i = 1, #MARAUTH_CONFIG_ACCESS_ROOT do
        if ( tostring(MARAUTH_CONFIG_ACCESS_ROOT[i]) == steamID64 ) then return true end
    end

    return false
end

--- Decides whether a SteamID64 may join. Answers entirely from RAM, because the only caller that matters runs inside `CheckPassword` where an async query cannot be awaited.
---
--- Order of precedence: an open server admits everyone; roots bypass a cold cache; a cold cache rejects; an active deny wins over group bypasses, manual passes and synchronized playtester passes; an expired manual pass is reported only when no other allowance applies.
---@realm server
---@param steamID64 string
---@return boolean bAllowed
---@return string|nil reason One of the `MARAUTH_ACCESS_REASON_*` codes when rejected.
---@return table|nil entry The entry the decision came from, for message substitution.
function access:Evaluate(steamID64)
    if ( !self:IsEnforcing() ) then return true end
    if ( !self:IsSteamID64(steamID64) ) then return false, MARAUTH_ACCESS_REASON_NOT_LISTED end

    if ( self:IsRoot(steamID64) ) then return true end
    if ( !self.bReady ) then return false, MARAUTH_ACCESS_REASON_NOT_READY end

    local deny = self:GetEntry(steamID64, MARAUTH_ACCESS_TYPE_DENY)
    if ( self:IsEntryActive(deny) ) then return false, MARAUTH_ACCESS_REASON_DENIED, deny end

    if ( self:CanGroupBypass(self.groups[steamID64]) ) then return true end

    local allow = self:GetEntry(steamID64, MARAUTH_ACCESS_TYPE_ALLOW)
    if ( self:IsEntryActive(allow) ) then return true end
    if ( self.playtesters and self.playtesters[steamID64] ) then return true end

    if ( istable(allow) ) then return false, MARAUTH_ACCESS_REASON_EXPIRED, allow end

    return false, MARAUTH_ACCESS_REASON_NOT_LISTED
end

--- Explains why a SteamID64 would currently be let in, walking the same order `Evaluate` does, as a fragment the caller places in its own sentence. For `accesscheck` alone: the gate never needs to know which rule admitted somebody, but whoever is asking "why is this account still getting in" always does, and with a bypass privilege in the picture the answer is no longer guessable from the roster.
---@realm server
---@param steamID64 string
---@return string reason A phrase reference the reader's client resolves, or text already in the server's language when the reason carries a value.
function access:DescribeAllowance(steamID64)
    if ( !self:IsEnforcing() ) then return "@admin.server.access.allowed.open" end
    if ( self:IsRoot(steamID64) ) then return "@admin.server.access.allowed.root" end

    local userGroup = self.groups[steamID64]
    if ( self:CanGroupBypass(userGroup) ) then return marauth.language:Get("admin.server.access.allowed.group", userGroup, MARAUTH_PRIV_ACCESS_BYPASS) end

    local allow = self:GetEntry(steamID64, MARAUTH_ACCESS_TYPE_ALLOW)
    if ( self:IsEntryActive(allow) ) then return marauth.language:Get("admin.server.access.allowed.expiring", self:FormatExpiry(allow)) end
    if ( self.playtesters and self.playtesters[steamID64] ) then return "@admin.server.access.allowed.playtester" end

    return "@admin.server.access.allowed.none"
end

--- Flattens the cache into a sorted array for the panel and the list command. Newest entries first, so a freshly added player appears at the top.
---@realm server
---@return table roster
function access:GetRoster()
    local roster = {}

    for _, bucket in pairs(self.entries) do
        for _, entry in pairs(bucket) do
            local bSuperseded = entry.type == MARAUTH_ACCESS_TYPE_ALLOW and !self:IsEntryActive(entry) and self.playtesters and self.playtesters[entry.steamID64]
            if ( !bSuperseded ) then
                roster[#roster + 1] = entry
            end
        end
    end

    for steamID64, entry in pairs(self.playtesters or {}) do
        if ( !self:IsEntryActive(self:GetEntry(steamID64, MARAUTH_ACCESS_TYPE_ALLOW)) ) then
            roster[#roster + 1] = entry
        end
    end

    table.sort(roster, function(a, b)
        if ( a.addedAt != b.addedAt ) then return a.addedAt > b.addedAt end

        return a.steamID64 < b.steamID64
    end)

    return roster
end

-- ---------------------------------------------------------------------------
-- Mutators
-- ---------------------------------------------------------------------------

--- Writes an entry into the cache and the database, replacing any existing entry of the same kind for that SteamID, then fires `OnAccessEntryAdded(entry, staff)`.
---@realm server
---@param steamID64 string Target account.
---@param entryType string One of the `MARAUTH_ACCESS_TYPE_*` constants.
---@param seconds number Lifetime in seconds; 0 for permanent.
---@param reason? string Free-text note, truncated to the column width.
---@param staff? Player Issuing staff member, or nil for console.
---@param name? string Cached display name for offline listing.
---@return boolean bSuccess
---@return table|nil entry
function access:Upsert(steamID64, entryType, seconds, reason, staff, name)
    if ( !self:IsSteamID64(steamID64) ) then return false end
    if ( entryType != MARAUTH_ACCESS_TYPE_ALLOW and entryType != MARAUTH_ACCESS_TYPE_DENY ) then return false end

    seconds = math.max(0, math.floor(tonumber(seconds) or 0))

    local staffID64 = IsValid(staff) and staff:SteamID64() or "CONSOLE"
    local staffName = IsValid(staff) and staff:Nick() or "Console"

    local existing = self:GetEntry(steamID64, entryType)
    local target = player.GetBySteamID64(steamID64)

    local entry = {
        id        = istable(existing) and existing.id or 0,
        steamID64 = steamID64,
        type      = entryType,
        name      = isstring(name) and name or ( IsValid(target) and target:Nick() or ( istable(existing) and existing.name or "" ) ),
        reason    = string.sub(isstring(reason) and string.Trim(reason) or "", 1, MARAUTH_ACCESS_REASON_MAX),
        addedBy   = staffID64,
        addedAt   = os.time(),
        expires   = seconds > 0 and ( os.time() + seconds ) or 0,
        data      = { addedByName = staffName },
    }

    cacheEntry(entry)

    local tableName = marauth.database:Table("access")

    if ( entry.id > 0 ) then
        local query = marauth.mysql:Update(tableName)
        query:Update("name", entry.name)
        query:Update("reason", entry.reason)
        query:Update("addedBy", entry.addedBy)
        query:Update("addedAt", entry.addedAt)
        query:Update("expires", entry.expires)
        query:Update("data", util.TableToJSON(entry.data))
        query:Where("id", entry.id)
        query:Execute()
    else
        local purge = marauth.mysql:Delete(tableName)
        purge:Where("steamID64", entry.steamID64)
        purge:Where("type", entry.type)
        purge:Execute()

        local query = marauth.mysql:Insert(tableName)
        query:Insert("steamID64", entry.steamID64)
        query:Insert("type", entry.type)
        query:Insert("name", entry.name)
        query:Insert("reason", entry.reason)
        query:Insert("addedBy", entry.addedBy)
        query:Insert("addedAt", entry.addedAt)
        query:Insert("expires", entry.expires)
        query:Insert("data", util.TableToJSON(entry.data))

        query:Callback(function(result, status, lastInsertID)
            if ( status == false ) then
                marauth.util:PrintError("[access] failed to store entry for " .. steamID64 .. ": " .. tostring(result))
                return
            end

            local stored = access:GetEntry(steamID64, entryType)
            if ( istable(stored) and stored.id == 0 ) then
                stored.id = tonumber(lastInsertID) or 0
            end
        end)

        query:Execute()
    end

    self:Broadcast()

    hook.Run("OnAccessEntryAdded", entry, staff)

    if ( IsValid(target) ) then
        self:KickIfBlocked(target)
    end

    return true, entry
end

--- Grants a player access to the server.
---@realm server
---@param steamID64 string
---@param seconds number Lifetime in seconds; 0 for permanent.
---@param reason? string
---@param staff? Player
---@param name? string
---@return boolean bSuccess
---@return table|nil entry
function access:Grant(steamID64, seconds, reason, staff, name)
    return self:Upsert(steamID64, MARAUTH_ACCESS_TYPE_ALLOW, seconds, reason, staff, name)
end

--- Blocks a player from the server. A deny outranks any allow they hold, so there is no need to revoke first.
---@realm server
---@param steamID64 string
---@param seconds number Lifetime in seconds; 0 for permanent.
---@param reason? string
---@param staff? Player
---@param name? string
---@return boolean bSuccess
---@return table|nil entry
function access:Deny(steamID64, seconds, reason, staff, name)
    return self:Upsert(steamID64, MARAUTH_ACCESS_TYPE_DENY, seconds, reason, staff, name)
end

--- Writes a display name onto every entry held for a SteamID. The roster is built from ids, so an account added before it ever joined has no name at all and one added years ago carries whoever they were then; the panel resolves the current Steam name and feeds it back through here, so the console list and every other admin's panel stop showing bare ids.
---@realm server
---@param steamID64 string
---@param name string Display name, trimmed and collapsed to a single line.
---@return boolean bChanged Whether anything was actually rewritten.
function access:SetEntryName(steamID64, name)
    if ( !self:IsSteamID64(steamID64) or !isstring(name) ) then return false end

    local collapsed = string.gsub(name, "%s+", " ")
    name = string.sub(string.Trim(collapsed), 1, MARAUTH_ACCESS_NAME_MAX)
    if ( name == "" ) then return false end

    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return false end

    local bChanged = false

    for _, entry in pairs(bucket) do
        if ( entry.name == name ) then continue end

        entry.name = name
        bChanged = true
    end

    if ( !bChanged ) then return false end

    local query = marauth.mysql:Update(marauth.database:Table("access"))
    query:Update("name", name)
    query:Where("steamID64", steamID64)
    query:Execute()

    self:Broadcast()

    return true
end

--- Deletes entries for a SteamID from the cache and the database, firing `OnAccessEntryRevoked(steamID64, entryType, removed, staff)` when any went.
---@realm server
---@param steamID64 string
---@param entryType? string Kind to remove. Omit to remove both.
---@param staff? Player Staff member responsible, or nil for the console.
---@return number removed How many entries were dropped.
function access:Revoke(steamID64, entryType, staff)
    if ( !self:IsSteamID64(steamID64) ) then return 0 end

    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return 0 end

    local removed = 0
    local tableName = marauth.database:Table("access")

    for kind, entry in pairs(bucket) do
        if ( entryType and kind != entryType ) then continue end

        bucket[kind] = nil
        removed = removed + 1

        local query = marauth.mysql:Delete(tableName)
        query:Where("steamID64", steamID64)
        query:Where("type", entry.type)
        query:Execute()
    end

    if ( !next(bucket) ) then
        self.entries[steamID64] = nil
    end

    if ( removed > 0 ) then
        self:Broadcast()

        hook.Run("OnAccessEntryRevoked", steamID64, entryType, removed, staff)

        local target = player.GetBySteamID64(steamID64)
        if ( IsValid(target) ) then
            self:KickIfBlocked(target)
        end
    end

    return removed
end

--- Drops every lapsed entry from the cache and the database.
---@realm server
---@return table expired Entries that were pruned, so the caller can act on the players behind them.
function access:PruneExpired()
    local expired = {}

    for steamID64, bucket in pairs(self.entries) do
        for kind, entry in pairs(bucket) do
            if ( self:IsEntryActive(entry) ) then continue end

            expired[#expired + 1] = entry
            bucket[kind] = nil
        end

        if ( !next(bucket) ) then
            self.entries[steamID64] = nil
        end
    end

    if ( #expired == 0 ) then return expired end

    local query = marauth.mysql:Delete(marauth.database:Table("access"))
    query:WhereGT("expires", 0)
    query:WhereLTE("expires", os.time())
    query:Execute()

    self:Broadcast()

    return expired
end

-- ---------------------------------------------------------------------------
-- Networking out
-- ---------------------------------------------------------------------------

local SYNC_CHUNK_SIZE = 32
local SYNC_CHUNK_INTERVAL = 0.05
local SYNC_TIMER = "marauth.admin.access.sync"

access.syncSnapshotID = access.syncSnapshotID or 0
access.syncTransfers = access.syncTransfers or {}

--- Builds a bounded client record without copying arbitrary server-side metadata into the wire payload.
---@realm server
---@param entry table Roster entry.
---@return table record Client-visible fields, capped below 1 KiB per entry when serialized.
local function networkEntry(entry)
    local data = istable(entry.data) and entry.data or {}

    return {
        id = tonumber(entry.id) or 0,
        steamID64 = string.sub(tostring(entry.steamID64 or ""), 1, 17),
        type = entry.type == MARAUTH_ACCESS_TYPE_DENY and MARAUTH_ACCESS_TYPE_DENY or MARAUTH_ACCESS_TYPE_ALLOW,
        name = string.sub(tostring(entry.name or ""), 1, MARAUTH_ACCESS_NAME_MAX),
        reason = string.sub(tostring(entry.reason or ""), 1, MARAUTH_ACCESS_REASON_MAX),
        addedBy = string.sub(tostring(entry.addedBy or ""), 1, MARAUTH_ACCESS_NAME_MAX),
        addedAt = tonumber(entry.addedAt) or 0,
        expires = tonumber(entry.expires) or 0,
        data = {
            source = isstring(data.source) and string.sub(data.source, 1, 64) or nil,
            addedByName = isstring(data.addedByName) and string.sub(data.addedByName, 1, MARAUTH_ACCESS_NAME_MAX) or nil,
        },
    }
end

--- Sends one chunk per recipient per interval, replacing superseded transfers and dropping disconnected or unauthorized recipients.
---@realm server
function access:SendNextRosterChunks()
    for client, transfer in pairs(self.syncTransfers) do
        if ( !IsValid(client) or !marauth.admin:CanAccessSection(client, "access") ) then
            self.syncTransfers[client] = nil
        else
            net.Start("marauth.access.sync")
                net.WriteTable(transfer.chunks[transfer.nextChunk])
            net.Send(client)

            transfer.nextChunk = transfer.nextChunk + 1

            if ( transfer.nextChunk > #transfer.chunks ) then
                self.syncTransfers[client] = nil
            end
        end
    end

    if ( !next(self.syncTransfers) ) then
        timer.Remove(SYNC_TIMER)
    end
end

--- Captures an immutable roster snapshot and queues small paced chunks, including one empty chunk when the roster is empty.
---@realm server
---@param targets table Array of authorized recipients.
function access:QueueRosterSync(targets)
    local roster = self:GetRoster()
    local count = math.max(1, math.ceil(#roster / SYNC_CHUNK_SIZE))
    local chunks = {}
    local bEnforce = self:IsEnforcing()

    self.syncSnapshotID = self.syncSnapshotID + 1

    for index = 1, count do
        local entries = {}
        local first = ( index - 1 ) * SYNC_CHUNK_SIZE + 1

        for i = first, math.min(first + SYNC_CHUNK_SIZE - 1, #roster) do
            entries[#entries + 1] = networkEntry(roster[i])
        end

        chunks[index] = {
            snapshotID = self.syncSnapshotID,
            chunkIndex = index,
            chunkCount = count,
            bEnforce = bEnforce,
            bReady = self.bReady == true,
            roster = entries,
        }
    end

    for i = 1, #targets do
        self.syncTransfers[targets[i]] = { chunks = chunks, nextChunk = 1 }
    end

    if ( timer.Exists(SYNC_TIMER) ) then return end

    timer.Create(SYNC_TIMER, SYNC_CHUNK_INTERVAL, 0, function()
        access:SendNextRosterChunks()
    end)
end

-- How many batches are currently open. A batch add walks the same `Upsert` every other caller does, and that broadcasts the whole roster on each write - two hundred pasted ids would otherwise push two hundred full rosters to every open panel.
access.batchDepth = access.batchDepth or 0

--- Suppresses roster broadcasts until the matching `EndBatch`. Nests, so a caller does not have to know whether it is already inside a batch.
---@realm server
function access:BeginBatch()
    self.batchDepth = self.batchDepth + 1
end

--- Ends a batch and pushes one roster if anything inside it asked to broadcast.
---@realm server
function access:EndBatch()
    self.batchDepth = math.max(0, self.batchDepth - 1)
    if ( self.batchDepth > 0 or !self.bBatchDirty ) then return end

    self.bBatchDirty = false
    self:Broadcast()
end

--- Pushes the roster to every online player who is allowed to see the access section. Called after each mutation so a second admin's open panel never shows a stale list.
---@realm server
function access:Broadcast()
    if ( self.batchDepth > 0 ) then
        self.bBatchDirty = true
        return
    end

    local targets = {}

    for _, target in player.Iterator() do
        if ( marauth.admin:CanAccessSection(target, "access") ) then
            targets[#targets + 1] = target
        end
    end

    if ( #targets == 0 ) then return end

    self:QueueRosterSync(targets)
end

--- Sends the roster to one player, used to answer an explicit request from a freshly opened panel.
---@realm server
---@param client Player
function access:SendTo(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    self:QueueRosterSync({ client })
end
