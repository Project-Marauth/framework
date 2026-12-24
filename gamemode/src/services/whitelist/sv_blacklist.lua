--- Server half of the blacklist: the table, the cache every check answers from, the mutators and the expiry sweep. Shaped after the access gate's roster (`addons/admin/server/access/access.lua`), which solved the same problem of a durations-and-reasons list that has to be readable synchronously.
---@realm server

-- One row per sanction. Registered here rather than in `sv_schema.lua` so the table travels with the service that owns it; `SetupTables` picks up anything present in `marauth.database.tables` when it runs, and `MigrateTable` ALTERs in a column added later.
marauth.database.tables.blacklists = marauth.database.tables.blacklists or {
    key = "blacklists",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"scope",     "VARCHAR(16) NOT NULL DEFAULT 'class'"},
        {"target",    "VARCHAR(64) NOT NULL DEFAULT ''"},
        {"reason",    "VARCHAR(255)"},
        {"issuedBy",  "VARCHAR(20)"},
        {"issuedAt",  "INT UNSIGNED"},
        {"expires",   "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"data",      "TEXT"},
    },
}

local REASON_MAX = 255

local VALID_SCOPES = {
    [MARAUTH_BLACKLIST_SCOPE_FACTION] = true,
    [MARAUTH_BLACKLIST_SCOPE_CLASS]   = true,
    [MARAUTH_BLACKLIST_SCOPE_FEATURE] = true,
}

--- Whether a string looks like a SteamID64. Thin alias over the boot-level helper, kept so this file's call sites read in its own vocabulary.
---@realm server
---@param value any
---@return boolean bValid
function marauth.blacklist:IsSteamID64(value)
    return marauth.util:IsSteamID64(value)
end

--- Whether a scope is one the system understands.
---@realm server
---@param scope any
---@return boolean bValid
function marauth.blacklist:IsValidScope(scope)
    return VALID_SCOPES[scope] == true
end

-- Turns a raw database row into the shape the checks work with, coercing the numeric columns that come back as strings under SQLite.
local function rowToEntry(row)
    if ( !istable(row) or !marauth.blacklist:IsSteamID64(row.steamID64) ) then return nil end

    return {
        id        = tonumber(row.id) or 0,
        steamID64 = row.steamID64,
        scope     = isstring(row.scope) and row.scope or MARAUTH_BLACKLIST_SCOPE_CLASS,
        target    = isstring(row.target) and row.target or "",
        reason    = isstring(row.reason) and row.reason or "",
        issuedBy  = isstring(row.issuedBy) and row.issuedBy or "",
        issuedAt  = tonumber(row.issuedAt) or 0,
        expires   = tonumber(row.expires) or 0,
    }
end

local function cacheEntry(entry)
    local bucket = marauth.blacklist.entries[entry.steamID64]
    if ( !istable(bucket) ) then
        bucket = {}
        marauth.blacklist.entries[entry.steamID64] = bucket
    end

    bucket[#bucket + 1] = entry
end

--- Loads every entry into memory. Blacklists are checked from inside join gates and chat handlers where an async query cannot be awaited, so the cache is the source of truth and the table is only its backing store.
---@realm server
function marauth.blacklist:Hydrate()
    self.entries = {}

    local query = marauth.mysql:Select(marauth.database:Table("blacklists"))
    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[blacklist] failed to load entries: " .. tostring(result))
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

        marauth.util:PrintSuccess("[blacklist] hydrated " .. count .. " entries.")

        for _, client in player.Iterator() do
            marauth.blacklist:Push(client)
        end
    end)

    query:Execute()
end

--- Sends a player their own active entries so client code can reflect them. Nobody ever receives anyone else's: a sanction is between the player and the staff who issued it.
---@realm server
---@param client Player
function marauth.blacklist:Push(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local entriesValue = self:GetFor(client)

    net.Start("marauth.blacklist.set")
        net.WriteTable(entriesValue, true)
    net.Send(client)
end

--- Every entry held against a SteamID64, expired ones included, which is what an admin list wants to show.
---@realm server
---@param steamID64 string
---@return table entries
function marauth.blacklist:GetAll(steamID64)
    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return {} end

    return bucket
end

--- Adds a sanction, firing `OnBlacklistAdded(entry, issuer)`. Re-adding the same (account, scope, target) triple replaces the existing entry rather than stacking a second one, so extending a blacklist is the same action as issuing it.
---@realm server
---@param steamID64 string Target account.
---@param scope string One of the `MARAUTH_BLACKLIST_SCOPE_*` constants.
---@param target string Faction id, class id or feature id.
---@param seconds number Lifetime in seconds; 0 for permanent.
---@param reason? string Free-text note, truncated to the column width.
---@param issuer? Player Staff member responsible, or nil for console.
---@return boolean success
---@return table|string entryOrReason
function marauth.blacklist:Add(steamID64, scope, target, seconds, reason, issuer)
    if ( !self:IsSteamID64(steamID64) ) then return false, "@whitelist.blacklist.steamid" end
    if ( !self:IsValidScope(scope) ) then return false, "@whitelist.blacklist.scope" end
    if ( !isstring(target) or target == "" ) then return false, "@whitelist.blacklist.target" end

    seconds = math.max(0, math.floor(tonumber(seconds) or 0))

    self:Remove(steamID64, scope, target, nil, true)

    local entry = {
        id        = 0,
        steamID64 = steamID64,
        scope     = scope,
        target    = target,
        reason    = string.sub(isstring(reason) and string.Trim(reason) or "", 1, REASON_MAX),
        issuedBy  = IsValid(issuer) and issuer:SteamID64() or "CONSOLE",
        issuedAt  = os.time(),
        expires   = seconds > 0 and ( os.time() + seconds ) or 0,
    }

    cacheEntry(entry)

    local query = marauth.mysql:Insert(marauth.database:Table("blacklists"))
    query:Insert("steamID64", entry.steamID64)
    query:Insert("scope", entry.scope)
    query:Insert("target", entry.target)
    query:Insert("reason", entry.reason)
    query:Insert("issuedBy", entry.issuedBy)
    query:Insert("issuedAt", entry.issuedAt)
    query:Insert("expires", entry.expires)

    query:Callback(function(result, status, lastInsertID)
        if ( status == false ) then
            marauth.util:PrintError("[blacklist] failed to store entry for " .. steamID64 .. ": " .. tostring(result))
            return
        end

        local stored = marauth.blacklist:Find(steamID64, scope, target)
        if ( istable(stored) and stored.id == 0 ) then
            stored.id = tonumber(lastInsertID) or 0
        end
    end)

    query:Execute()

    local client = player.GetBySteamID64(steamID64)
    if ( IsValid(client) ) then
        self:Push(client)
    end

    marauth.player:ReportSanction(steamID64, "note", "Blacklisted from " .. scope .. " \"" .. target .. "\"" .. ( entry.reason != "" and ( ": " .. entry.reason ) or "" ), entry.issuedBy, seconds)

    hook.Run("OnBlacklistAdded", entry, issuer)

    return true, entry
end

--- Finds the live entry for an (account, scope, target) triple, expired or not.
---@realm server
---@param steamID64 string
---@param scope string
---@param target string
---@return table|nil entry
function marauth.blacklist:Find(steamID64, scope, target)
    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return nil end

    for i = 1, #bucket do
        if ( bucket[i].scope == scope and bucket[i].target == target ) then return bucket[i] end
    end

    return nil
end

--- Lifts a sanction, from the cache and the table, firing `OnBlacklistRemoved(steamID64, scope, target, issuer)` unless a replacement is about to take its place.
---@realm server
---@param steamID64 string
---@param scope string
---@param target string
---@param issuer? Player Staff member responsible, or nil for console.
---@param bReplacing? boolean The entry is being replaced, so nothing was really lifted.
---@return boolean bRemoved
function marauth.blacklist:Remove(steamID64, scope, target, issuer, bReplacing)
    local bucket = self.entries[steamID64]
    if ( !istable(bucket) ) then return false end

    local bRemoved = false
    for i = #bucket, 1, -1 do
        if ( bucket[i].scope != scope or bucket[i].target != target ) then continue end

        table.remove(bucket, i)
        bRemoved = true
    end

    if ( !bRemoved ) then return false end

    if ( !next(bucket) ) then
        self.entries[steamID64] = nil
    end

    local query = marauth.mysql:Delete(marauth.database:Table("blacklists"))
    query:Where("steamID64", steamID64)
    query:Where("scope", scope)
    query:Where("target", target)
    query:Execute()

    local client = player.GetBySteamID64(steamID64)
    if ( IsValid(client) ) then
        self:Push(client)
    end

    if ( !bReplacing ) then
        hook.Run("OnBlacklistRemoved", steamID64, scope, target, issuer)
    end

    return true
end

--- Drops every lapsed entry from the cache and the table. Nothing is kicked: a blacklist bars a role or a feature, never the server itself.
---@realm server
---@return number pruned
function marauth.blacklist:PruneExpired()
    local pruned = 0
    local affected = {}

    for steamID64, bucket in pairs(self.entries) do
        for i = #bucket, 1, -1 do
            if ( self:IsEntryActive(bucket[i]) ) then continue end

            table.remove(bucket, i)
            pruned = pruned + 1
            affected[steamID64] = true
        end

        if ( !next(bucket) ) then
            self.entries[steamID64] = nil
        end
    end

    if ( pruned == 0 ) then return 0 end

    local query = marauth.mysql:Delete(marauth.database:Table("blacklists"))
    query:WhereGT("expires", 0)
    query:WhereLTE("expires", os.time())
    query:Execute()

    for steamID64 in pairs(affected) do
        local client = player.GetBySteamID64(steamID64)
        if ( IsValid(client) ) then
            self:Push(client)
        end
    end

    return pruned
end

hook.Add("OnDatabaseTablesReady", "marauth.blacklist.hydrate", function()
    marauth.blacklist:Hydrate()
end)

hook.Add("PlayerInitialSpawn", "marauth.blacklist.push", function(client)
    marauth.blacklist:Push(client)
end)

timer.Create("marauth.blacklist.sweep", math.max(10, tonumber(MARAUTH_CONFIG_BLACKLIST_SWEEP_INTERVAL) or 60), 0, function()
    marauth.blacklist:PruneExpired()
end)
