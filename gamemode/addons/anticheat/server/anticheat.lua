--- The part of the anti-cheat that decides what a detection is worth: the tables everything else writes into, the exemptions, the kill switch, the rate limiter, and `Flag`, which is the single place a verdict becomes a kick or a ban.
---
--- Loaded first of the `core/` files because they sort alphabetically and every one of them calls into this.
---@realm server

local anticheat = marauth.anticheat

-- One row per account. Everything that is a property of who is connecting rather than of what they are connecting from.
marauth.database.tables.anticheat_account = marauth.database.tables.anticheat_account or {
    key = "anticheat_account",
    primaryKey = "steamID64",
    columns = {
        {"steamID64",      "VARCHAR(20) NOT NULL"},
        {"ownerID64",      "VARCHAR(20)"},
        {"riskScore",      "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"bExempt",        "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"bSharedMachine", "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"firstSeen",      "INT UNSIGNED"},
        {"lastSeen",       "INT UNSIGNED"},
        {"data",           "TEXT"},
    },
}

-- One row per (account, machine) pair: an edge, not a record of either end. The unique index that stops this duplicating is added by hand in `OnDatabaseTablesReady`, because the table builder can only express a single-column primary key.
marauth.database.tables.anticheat_device = marauth.database.tables.anticheat_device or {
    key = "anticheat_device",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"nonce",     "VARCHAR(64) NOT NULL"},
        {"firstSeen", "INT UNSIGNED"},
        {"lastSeen",  "INT UNSIGNED"},
        {"seenCount", "INT UNSIGNED NOT NULL DEFAULT 1"},
    },
}

-- The reported traits for one account, as a JSON blob. Stored whole rather than one row per trait because they are only ever read together, and scored in Lua where the comparison needs every value at once anyway.
marauth.database.tables.anticheat_fingerprint = marauth.database.tables.anticheat_fingerprint or {
    key = "anticheat_fingerprint",
    primaryKey = "steamID64",
    columns = {
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"params",    "TEXT"},
        {"updatedAt", "INT UNSIGNED"},
    },
}

-- Append-only record of which accounts were seen on which addresses. A `lastIP` column on the account could not answer this: an account that was on one address yesterday and another today would stop linking to the first the moment it moved.
marauth.database.tables.anticheat_ip_seen = marauth.database.tables.anticheat_ip_seen or {
    key = "anticheat_ip_seen",
    primaryKey = "id",
    columns = {
        {"id",        "INT NOT NULL AUTO_INCREMENT"},
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"ip",        "VARCHAR(45) NOT NULL"},
        {"asn",       "VARCHAR(16)"},
        {"firstSeen", "INT UNSIGNED"},
        {"lastSeen",  "INT UNSIGNED"},
    },
}

-- Cached proxy verdicts. `status` is what keeps a bad API day from poisoning the corpus: without it, "we asked and it errored" and "we asked and it said clean" are the same row and every player checked during the outage is permanently remembered as clean.
marauth.database.tables.anticheat_ip = marauth.database.tables.anticheat_ip or {
    key = "anticheat_ip",
    primaryKey = "ip",
    columns = {
        {"ip",        "VARCHAR(45) NOT NULL"},
        {"status",    "VARCHAR(16) NOT NULL DEFAULT 'unknown'"},
        {"bProxy",    "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"type",      "VARCHAR(32)"},
        {"provider",  "TEXT"},
        {"asn",       "VARCHAR(16)"},
        {"country",   "VARCHAR(8)"},
        {"risk",      "INT UNSIGNED NOT NULL DEFAULT 0"},
        {"checkedAt", "INT UNSIGNED"},
    },
}

-- Account pairs staff have vouched for. Two brothers on one PC, a couple sharing a machine: linked once, and the alt rule leaves them alone from then on.
marauth.database.tables.anticheat_link = marauth.database.tables.anticheat_link or {
    key = "anticheat_link",
    primaryKey = "id",
    columns = {
        {"id",       "INT NOT NULL AUTO_INCREMENT"},
        {"idA",      "VARCHAR(20) NOT NULL"},
        {"idB",      "VARCHAR(20) NOT NULL"},
        {"linkedBy", "VARCHAR(20)"},
        {"linkedAt", "INT UNSIGNED"},
        {"reason",   "VARCHAR(255)"},
    },
}

-- Per-account state, hydrated once and written through. `bExempt` and `bSharedMachine` are stored as integers and read with `tonumber(x) == 1`, because SQLite hands every column back as a string and `"0"` is truthy in Lua - reading them raw would make the entire playerbase exempt and this whole addon a no-op.
anticheat.accounts = anticheat.accounts or {}

-- Vouched pairs, as a symmetric set keyed `idA .. ":" .. idB` in both directions, so a lookup never has to try it the other way round.
anticheat.links = anticheat.links or {}

-- Open flags, keyed by SteamID64 then by kind. Live only: this is what staff are looking at, not an audit trail. The lasting record of anything that mattered is the ban row it produced.
anticheat.openFlags = anticheat.openFlags or {}

anticheat.bReady = anticheat.bReady or false

-- Timestamps of the automatic bans issued recently, oldest first. Walked and trimmed on every auto-ban to decide whether the rate limiter has tripped.
anticheat.recentBans = anticheat.recentBans or {}

local STATE_PATH = marauth.util:BuildDataPath("anticheat", { scope = "project" })

-- ---------------------------------------------------------------------------
-- Enforcement state
-- ---------------------------------------------------------------------------
-- The on/off switch lives in a small JSON file rather than in SQL, and is read synchronously at include time. That is deliberate: it has to answer correctly while the database is still connecting, and a bad restart is exactly the moment somebody needs to be able to turn this off.

--- Reads the persisted enforcement flag, seeding from `MARAUTH_CONFIG_ANTICHEAT_ENFORCE` the first time the server runs with no state file.
---@realm server
function anticheat:LoadState()
    local state = marauth.util:ReadJSON(STATE_PATH)

    if ( istable(state) and state.bEnforce != nil ) then
        self.bEnforce = state.bEnforce == true
        return
    end

    self.bEnforce = MARAUTH_CONFIG_ANTICHEAT_ENFORCE == true
end

--- Writes the enforcement flag back to disk.
---@realm server
function anticheat:SaveState()
    marauth.util:WriteJSON(STATE_PATH, { bEnforce = self.bEnforce == true })
end

--- Whether detections are allowed to act. With this off everything still runs and still records - the flags, the fingerprints, the proxy verdicts - but nobody is removed and nothing is banned.
---@realm server
---@return boolean bEnforcing
function anticheat:IsEnforcing()
    return self.bEnforce == true
end

--- Turns enforcement on or off, persisting the choice so it survives a restart, and fires `OnServerSettingChanged("anticheat.enforce", value, previous, staff)` when the state moved.
---@realm server
---@param bEnforce boolean
---@param staff? Player Staff member responsible, or nil for the console and the rate limiter.
---@return boolean bEnforcing The state actually in effect afterwards.
function anticheat:SetEnforcing(bEnforce, staff)
    local bPrevious = self.bEnforce == true

    self.bEnforce = bEnforce == true
    self:SaveState()

    marauth.util:Print("[anticheat] enforcement " .. ( self.bEnforce and "enabled." or "disabled - detections are recorded but nobody is actioned." ))

    self:Broadcast()

    if ( self.bEnforce != bPrevious ) then
        hook.Run("OnServerSettingChanged", "anticheat.enforce", self.bEnforce, bPrevious, staff)
    end

    return self.bEnforce
end

anticheat:LoadState()

-- ---------------------------------------------------------------------------
-- Exemptions
-- ---------------------------------------------------------------------------

--- The stored state for an account, created empty on first use so callers never have to check.
---@realm server
---@param steamID64 string
---@return table account
function anticheat:GetAccount(steamID64)
    local account = self.accounts[steamID64]

    if ( !istable(account) ) then
        account = {
            steamID64      = steamID64,
            ownerID64      = "",
            riskScore      = 0,
            bExempt        = false,
            bSharedMachine = false,
            firstSeen      = os.time(),
            lastSeen       = os.time(),
            vpnAddresses   = {},
        }

        self.accounts[steamID64] = account
    end

    return account
end

--- Whether an address is on the local network, and so exempt from everything when `_LAN_EXEMPT` is on.
---@realm server
---@param ip? string
---@return boolean bLocal
function anticheat:IsLocalAddress(ip)
    if ( !isstring(ip) or ip == "" ) then return true end
    if ( ip == "127.0.0.1" or ip == "localhost" or ip == "loopback" ) then return true end
    if ( string.StartsWith(ip, "10.") or string.StartsWith(ip, "192.168.") ) then return true end

    local second = tonumber(string.match(ip, "^172%.(%d+)%."))

    return second != nil and second >= 16 and second <= 31
end

--- Whether a player is outside the anti-cheat's remit entirely.
---
--- The listen-server host, bots and singleplayer are excluded because none of them is a connection to screen. LAN is excluded by default because a development box running several clients at once shares one installation, one address and one identity file - the exact signature an alt account produces.
---@realm server
---@param client Player
---@return boolean bExempt
function anticheat:IsExempt(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return true end
    if ( client:IsBot() or client:IsListenServerHost() ) then return true end
    if ( game.SinglePlayer() ) then return true end

    local steamID64 = client:SteamID64()
    if ( marauth.ban:IsRoot(steamID64) ) then return true end
    if ( client:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_BYPASS) ) then return true end

    if ( self.accounts[steamID64] and self.accounts[steamID64].bExempt ) then return true end

    if ( MARAUTH_CONFIG_ANTICHEAT_LAN_EXEMPT and self:IsLocalAddress(marauth.ban:NormalizeIP(client:IPAddress())) ) then return true end

    return false
end

--- Whether two accounts have been vouched for as legitimately sharing a machine.
---@realm server
---@param idA string
---@param idB string
---@return boolean bLinked
function anticheat:AreLinked(idA, idB)
    return self.links[idA .. ":" .. idB] == true
end

-- ---------------------------------------------------------------------------
-- Persistence
-- ---------------------------------------------------------------------------

--- Issues one index creation, only when it is not already there.
---
--- The two backends need different handling. SQLite takes `IF NOT EXISTS` and stays quiet. MySQL has no such clause on `CREATE INDEX` and answers a duplicate with error 1061, and the wrapper reports every failed query through `ErrorNoHalt` before it reaches a callback - so blindly re-issuing these would print four errors into the console on every single boot after the first. Asking `SHOW INDEX` first costs one query at startup and keeps the log honest, so an error that does appear there is a real one.
---@realm server
---@param name string Index name.
---@param tableName string Fully-qualified table the index sits on.
---@param columns string Column list, already parenthesised.
---@param bUnique boolean Whether the index is unique.
local function ensureIndex(name, tableName, columns, bUnique)
    local unique = bUnique and "UNIQUE " or ""

    if ( marauth.mysql.module != "mysqloo" ) then
        marauth.mysql:RawQuery("CREATE " .. unique .. "INDEX IF NOT EXISTS " .. name .. " ON " .. tableName .. " " .. columns)
        return
    end

    marauth.mysql:RawQuery("SHOW INDEX FROM " .. tableName .. " WHERE Key_name = '" .. name .. "'", function(result, status)
        if ( status == false ) then return end
        if ( istable(result) and #result > 0 ) then return end

        marauth.mysql:RawQuery("CREATE " .. unique .. "INDEX " .. name .. " ON " .. tableName .. " " .. columns)
    end)
end

--- Adds the indexes the table builder cannot express. `CreateTable` supports columns plus one single-column primary key and has no `:Index()`, but `anticheat_device` is queried by `nonce` on every single connection and grows one row per account per machine forever - without an index that is a full scan per join.
---
--- The unique pair indexes are load-bearing for a second reason: `InsertIgnore` has nothing to collide with until they exist, so without them every repeat reply inserts another edge and `seenCount` is never right.
---@realm server
function anticheat:EnsureIndexes()
    local device = marauth.database:Table("anticheat_device")
    local seen = marauth.database:Table("anticheat_ip_seen")

    ensureIndex("idx_anticheat_device_pair", device, "(steamID64, nonce)", true)
    ensureIndex("idx_anticheat_device_nonce", device, "(nonce)", false)
    ensureIndex("idx_anticheat_seen_pair", seen, "(steamID64, ip)", true)
    ensureIndex("idx_anticheat_seen_ip", seen, "(ip)", false)
end

--- Widens existing MySQL IP-verdict tables to store the provider's full name.
---@realm server
---@param callback? function
function anticheat:EnsureIPProviderColumn(callback)
    local function finish(bSuccess)
        if ( isfunction(callback) ) then callback(bSuccess) end
    end

    if ( marauth.mysql.module != "mysqloo" ) then
        finish(true)
        return
    end

    local tableName = marauth.database:Table("anticheat_ip")
    marauth.mysql:RawQuery("SHOW COLUMNS FROM `" .. tableName .. "` WHERE Field = 'provider'", function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[anticheat] failed to inspect IP provider column: " .. tostring(result))
            finish(false)
            return
        end

        local column = istable(result) and result[1]
        if ( !istable(column) or !isstring(column.Type) ) then
            marauth.util:PrintError("[anticheat] could not find the IP provider column")
            finish(false)
            return
        end

        if ( string.find(string.lower(column.Type), "text", 1, true) ) then
            finish(true)
            return
        end

        marauth.mysql:RawQuery("ALTER TABLE `" .. tableName .. "` MODIFY COLUMN `provider` TEXT", function(alterResult, alterStatus)
            if ( alterStatus == false ) then
                marauth.util:PrintError("[anticheat] failed to widen IP provider column: " .. tostring(alterResult))
                finish(false)
                return
            end

            marauth.util:PrintSuccess("[anticheat] widened IP provider column")
            finish(true)
        end)
    end)
end

--- Reads one account row into the cache. Both flags go through `tonumber(x) == 1` rather than being read as booleans, for the reason spelled out on `anticheat.accounts`.
---@realm server
---@param row table
local function cacheAccount(row)
    if ( !istable(row) or !marauth.util:IsSteamID64(row.steamID64) ) then return end

    anticheat.accounts[row.steamID64] = {
        steamID64      = row.steamID64,
        ownerID64      = isstring(row.ownerID64) and row.ownerID64 or "",
        riskScore      = tonumber(row.riskScore) or 0,
        bExempt        = tonumber(row.bExempt) == 1,
        bSharedMachine = tonumber(row.bSharedMachine) == 1,
        firstSeen      = tonumber(row.firstSeen) or 0,
        lastSeen       = tonumber(row.lastSeen) or 0,
        vpnAddresses   = marauth.util:DecodeJSON(row.data, {}).vpnAddresses or {},
    }
end

--- Loads the accounts and the vouched pairs, then opens the addon for business. Nothing is written and no rule runs until this finishes: a cold cache means every connecting account looks brand new and every machine looks unclaimed, which is the one state in which an alt rule would be confidently wrong about everybody.
---@realm server
function anticheat:Hydrate()
    self.accounts = {}
    self.links = {}

    local accounts = marauth.mysql:Select(marauth.database:Table("anticheat_account"))
    accounts:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[anticheat] failed to load accounts: " .. tostring(result))
            return
        end

        if ( istable(result) ) then
            for i = 1, #result do
                cacheAccount(result[i])
            end
        end

        anticheat.bReady = true
        marauth.util:PrintSuccess("[anticheat] hydrated " .. table.Count(anticheat.accounts) .. " accounts. Enforcement is " .. ( anticheat:IsEnforcing() and "ON" or "OFF" ) .. ".")

        anticheat:Broadcast()
    end)

    accounts:Execute()

    local links = marauth.mysql:Select(marauth.database:Table("anticheat_link"))
    links:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[anticheat] failed to load account links: " .. tostring(result))
            return
        end

        if ( !istable(result) ) then return end

        for i = 1, #result do
            local row = result[i]
            if ( !marauth.util:IsSteamID64(row.idA) or !marauth.util:IsSteamID64(row.idB) ) then continue end

            anticheat.links[row.idA .. ":" .. row.idB] = true
            anticheat.links[row.idB .. ":" .. row.idA] = true
        end
    end)

    links:Execute()
end

--- Writes one account's state back. Called after anything that changes it rather than on a timer, because the values are small and losing one to a crash would silently re-arm a rule against somebody staff had already excused.
---@realm server
---@param steamID64 string
function anticheat:SaveAccount(steamID64)
    local account = self.accounts[steamID64]
    if ( !istable(account) ) then return end

    local tableName = marauth.database:Table("anticheat_account")
    local payload = util.TableToJSON({ vpnAddresses = account.vpnAddresses })

    local update = marauth.mysql:Update(tableName)
    update:Update("ownerID64", account.ownerID64)
    update:Update("riskScore", account.riskScore)
    update:Update("bExempt", account.bExempt and 1 or 0)
    update:Update("bSharedMachine", account.bSharedMachine and 1 or 0)
    update:Update("lastSeen", account.lastSeen)
    update:Update("data", payload)
    update:Where("steamID64", steamID64)
    update:Execute()

    local insert = marauth.mysql:InsertIgnore(tableName)
    insert:Insert("steamID64", steamID64)
    insert:Insert("ownerID64", account.ownerID64)
    insert:Insert("riskScore", account.riskScore)
    insert:Insert("bExempt", account.bExempt and 1 or 0)
    insert:Insert("bSharedMachine", account.bSharedMachine and 1 or 0)
    insert:Insert("firstSeen", account.firstSeen)
    insert:Insert("lastSeen", account.lastSeen)
    insert:Insert("data", payload)
    insert:Execute()
end

--- Vouches for two accounts as legitimately sharing a machine, so the alt rule stops firing on the pair, and fires `OnAnticheatAccountsLinked(idA, idB, staff)`.
---@realm server
---@param idA string
---@param idB string
---@param staff? Player|string
---@param reason? string
---@return boolean bSuccess
function anticheat:Link(idA, idB, staff, reason)
    if ( !marauth.util:IsSteamID64(idA) or !marauth.util:IsSteamID64(idB) ) then return false end
    if ( idA == idB ) then return false end
    if ( self:AreLinked(idA, idB) ) then return true end

    self.links[idA .. ":" .. idB] = true
    self.links[idB .. ":" .. idA] = true

    local staffID64 = marauth.util:IsValidPlayer(staff) and staff:SteamID64() or ( isstring(staff) and staff or "CONSOLE" )

    local query = marauth.mysql:Insert(marauth.database:Table("anticheat_link"))
    query:Insert("idA", idA)
    query:Insert("idB", idB)
    query:Insert("linkedBy", staffID64)
    query:Insert("linkedAt", os.time())
    query:Insert("reason", isstring(reason) and string.sub(reason, 1, 255) or "")
    query:Execute()

    marauth.util:Print("[anticheat] linked " .. idA .. " and " .. idB .. " as one household.")

    hook.Run("OnAnticheatAccountsLinked", idA, idB, staff)

    return true
end

--- Removes a vouched pair, so the alt rule applies to them again.
---@realm server
---@param idA string
---@param idB string
---@return boolean bRemoved
function anticheat:Unlink(idA, idB)
    if ( !self:AreLinked(idA, idB) ) then return false end

    self.links[idA .. ":" .. idB] = nil
    self.links[idB .. ":" .. idA] = nil

    local query = marauth.mysql:Delete(marauth.database:Table("anticheat_link"))
    query:Where("idA", idA)
    query:Where("idB", idB)
    query:Execute()

    local mirror = marauth.mysql:Delete(marauth.database:Table("anticheat_link"))
    mirror:Where("idA", idB)
    mirror:Where("idB", idA)
    mirror:Execute()

    return true
end

--- Marks an account as exempt from every detector, or takes that back, firing `OnAnticheatExemptionChanged(steamID64, bExempt, staff)`.
---@realm server
---@param steamID64 string
---@param bExempt boolean
---@param staff? Player Staff member responsible, or nil for the console.
---@return boolean bSuccess
function anticheat:SetExempt(steamID64, bExempt, staff)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return false end

    local account = self:GetAccount(steamID64)
    account.bExempt = bExempt == true

    self:SaveAccount(steamID64)

    if ( account.bExempt ) then
        self:ClearFlag(steamID64)
    end

    self:Broadcast()

    hook.Run("OnAnticheatExemptionChanged", steamID64, account.bExempt, staff)

    return true
end

-- ---------------------------------------------------------------------------
-- Dispatch
-- ---------------------------------------------------------------------------

--- What a kind of detection is configured to do.
---@realm server
---@param kind string One of the `MARAUTH_ANTICHEAT_FLAG_*` values.
---@return string action One of the `MARAUTH_ANTICHEAT_ACTION_*` values.
function anticheat:GetAction(kind)
    local actions = istable(MARAUTH_CONFIG_ANTICHEAT_ACTIONS) and MARAUTH_CONFIG_ANTICHEAT_ACTIONS or {}

    return isstring(actions[kind]) and actions[kind] or MARAUTH_ANTICHEAT_ACTION_FLAG
end

--- The copy a removed player is shown for a kind of detection, in the server's language.
---@realm server
---@param kind string
---@return string message
function anticheat:GetMessage(kind)
    local messages = istable(MARAUTH_CONFIG_ANTICHEAT_MESSAGES) and MARAUTH_CONFIG_ANTICHEAT_MESSAGES or {}

    return marauth.language:Get(isstring(messages[kind]) and messages[kind] or "anticheat.kick.default")
end

--- Whether another automatic ban may be issued, trimming the window as it goes.
---
--- This is the circuit breaker. A rule that starts matching everybody will hit the limit within a minute, and it is far better for the anti-cheat to switch itself off and say so than to work through the playerbase unattended.
---@realm server
---@return boolean bAllowed
function anticheat:CanAutoBan()
    local window = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_WINDOW) or 600)
    local limit = math.max(1, tonumber(MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_LIMIT) or 5)
    local cutoff = os.time() - window

    local kept = {}
    for i = 1, #self.recentBans do
        if ( self.recentBans[i] >= cutoff ) then
            kept[#kept + 1] = self.recentBans[i]
        end
    end

    self.recentBans = kept

    if ( #kept < limit ) then return true end

    marauth.util:PrintError("[anticheat] rate limit tripped: " .. #kept .. " automatic bans in " .. window .. "s. Disabling enforcement - review the flags before turning it back on.")
    self:SetEnforcing(false)

    return false
end

--- Records a detection and applies whatever it is configured to do.
---
--- Every detector comes through here, and it is the only place a verdict turns into a kick or a ban. That is what makes the kill switch, the rate limiter and the exemptions impossible to route around by accident: there is one door.
---
--- Fires `CanAnticheatFlag(steamID64, kind, reason)` before anything is recorded; return false to drop the detection without a flag, a kick or a ban. Fires `OnAnticheatFlagged(steamID64, kind, reason, action)` once the verdict has been carried out. Evidence is left off the hook, because it holds addresses and machine details that have no business leaving the server.
---@realm server
---@param steamID64 string The account the detection is about.
---@param kind string One of the `MARAUTH_ANTICHEAT_FLAG_*` values.
---@param reason string Human-readable explanation, stored on the flag and on any ban it produces.
---@param data? table Evidence: the matched account, the similarity score, the proxy verdict. Stored verbatim so a staff member reading an appeal can see what the rule actually saw.
---@return string action What was actually done.
function anticheat:Flag(steamID64, kind, reason, data)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return MARAUTH_ANTICHEAT_ACTION_OFF end
    if ( !self.bReady ) then return MARAUTH_ANTICHEAT_ACTION_OFF end
    if ( hook.Run("CanAnticheatFlag", steamID64, kind, reason) == false ) then return MARAUTH_ANTICHEAT_ACTION_OFF end

    local action = self:ApplyFlag(steamID64, kind, reason, istable(data) and data or {})

    hook.Run("OnAnticheatFlagged", steamID64, kind, reason, action)

    return action
end

--- Stores a flag and carries out what its kind is configured to do. Only `Flag` calls this.
---@realm server
---@param steamID64 string The account the detection is about.
---@param kind string One of the `MARAUTH_ANTICHEAT_FLAG_*` values.
---@param reason string Human-readable explanation.
---@param data table Evidence.
---@return string action What was actually done.
function anticheat:ApplyFlag(steamID64, kind, reason, data)
    local flags = self.openFlags[steamID64]
    if ( !istable(flags) ) then
        flags = {}
        self.openFlags[steamID64] = flags
    end

    flags[kind] = {
        kind    = kind,
        reason  = reason,
        data    = data,
        raisedAt = os.time(),
    }

    marauth.util:PrintWarning("[anticheat] " .. self:GetFlagLabel(kind) .. " on " .. steamID64 .. ": " .. tostring(reason))

    self:Broadcast()

    local action = self:GetAction(kind)
    if ( action == MARAUTH_ANTICHEAT_ACTION_OFF or action == MARAUTH_ANTICHEAT_ACTION_FLAG ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end
    if ( !self:IsEnforcing() ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end

    local target = player.GetBySteamID64(steamID64)
    if ( IsValid(target) and self:IsExempt(target) ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end

    if ( action == MARAUTH_ANTICHEAT_ACTION_KICK ) then
        if ( !IsValid(target) ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end

        target:Kick(self:GetMessage(kind), "anticheat")

        return MARAUTH_ANTICHEAT_ACTION_KICK
    end

    if ( !self:CanAutoBan() ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end

    local source = isstring(data.source) and data.source or ( "anticheat." .. kind )

    local bSuccess = marauth.ban:Ban(MARAUTH_BAN_KIND_STEAMID, steamID64, 0, reason, "CONSOLE", {
        source   = source,
        incident = isstring(data.incident) and data.incident or "",
        name     = IsValid(target) and target:Nick() or "",
        data     = data,
    })

    if ( !bSuccess ) then return MARAUTH_ANTICHEAT_ACTION_FLAG end

    self.recentBans[#self.recentBans + 1] = os.time()

    if ( IsValid(target) ) then
        target:Kick(self:GetMessage(kind), "anticheat")
    end

    return MARAUTH_ANTICHEAT_ACTION_BAN
end

--- Clears one open flag, or every flag on an account when no kind is given.
---@realm server
---@param steamID64 string
---@param kind? string
function anticheat:ClearFlag(steamID64, kind)
    if ( !istable(self.openFlags[steamID64]) ) then return end

    if ( isstring(kind) ) then
        self.openFlags[steamID64][kind] = nil
    else
        self.openFlags[steamID64] = nil
    end

    self:Broadcast()
end

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------

--- The open flags flattened into the array the panel renders, newest first.
---@realm server
---@return table entries
function anticheat:GetFlagList()
    local entries = {}

    for steamID64, flags in pairs(self.openFlags) do
        for kind, flag in pairs(flags) do
            local account = self.accounts[steamID64]

            entries[#entries + 1] = {
                steamID64      = steamID64,
                kind           = kind,
                reason         = flag.reason,
                data           = flag.data,
                raisedAt       = flag.raisedAt,
                riskScore      = account and account.riskScore or 0,
                bExempt        = account and account.bExempt or false,
                bSharedMachine = account and account.bSharedMachine or false,
            }
        end
    end

    table.sort(entries, function(a, b) return a.raisedAt > b.raisedAt end)

    return entries
end

--- Sends the current state to one staff member.
---@realm server
---@param client Player
function anticheat:SendTo(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local payload = {
        bReady    = self.bReady,
        bEnforce  = self:IsEnforcing(),
        flags     = self:GetFlagList(),
    }

    local packed = sfs.encode(payload)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.anticheat.sync")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end

--- Pushes the current state to everyone allowed to see it.
---@realm server
function anticheat:Broadcast()
    local targets = {}

    for _, target in player.Iterator() do
        if ( target:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_VIEW) ) then
            targets[#targets + 1] = target
        end
    end

    if ( #targets == 0 ) then return end

    local payload = {
        bReady   = self.bReady,
        bEnforce = self:IsEnforcing(),
        flags    = self:GetFlagList(),
    }

    local packed = sfs.encode(payload)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.anticheat.sync")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(targets)
end
