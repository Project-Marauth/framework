---@class marauth.database
--- Database integration for the Marauth framework. Wraps the bundled MySQL/SQLite wrapper (`marauth.mysql`) to provide connection management, table initialization, and schema definitions for core gameplay data (players, characters).
---@field connected boolean Whether the database is currently connected and ready.
---@field tables table Registered table definitions keyed by short table key.
marauth.database = marauth.database or {}
marauth.database.connected = marauth.database.connected or false
marauth.database.tables = marauth.database.tables or {}

-- Default connection settings. A schema may override `MARAUTH_CONFIG_DATABASE` before `GM:Initialize`, and the server's own `data/marauth/database.json` overrides the connection keys at connect time, so passwords never live in a repository. Defaults to SQLite so the framework boots with no external dependencies. Keys a schema leaves out keep these values.
local DATABASE_DEFAULTS = {
    module = "sqlite",
    host = "127.0.0.1",
    port = 3306,
    username = "",
    password = "",
    database = "marauth",
    -- Prefix prepended to every framework table name. Schemas override this after `DeriveGamemode("marauth")` to keep their characters / inventories / items isolated (e.g. "marauth_hl2rp" → `marauth_hl2rp_characters`). The default keeps the legacy table names (`marauth_*`) so existing deployments don't lose data after this change.
    prefix = "marauth",
    thinkInterval = 1,
}

MARAUTH_CONFIG_DATABASE = MARAUTH_CONFIG_DATABASE or {}

for key, value in pairs(DATABASE_DEFAULTS) do
    if ( MARAUTH_CONFIG_DATABASE[key] == nil ) then
        MARAUTH_CONFIG_DATABASE[key] = value
    end
end

-- Server-only connection file under `garrysmod/data`, read at connect time. It holds the keys in `MARAUTH_DATABASE_FILE_KEYS`, for example `{"module": "mysql", "host": "172.18.0.1", "port": 3306, "username": "u1_x", "password": "...", "database": "s1_x"}`. It may also hold named connections under `profiles` and pick one with `profile`, for example `{"profile": "playtest", "profiles": {"production": {...}, "playtest": {...}}}`: top-level keys apply first, then the chosen profile's keys over them.
MARAUTH_DATABASE_CONFIG_FILE = "marauth/database.json"

-- The keys `data/marauth/database.json` may set. The table prefix is not among them: it belongs to the schema, and moving it would hide every existing row.
MARAUTH_DATABASE_FILE_KEYS = {
    module = true,
    host = true,
    port = true,
    username = true,
    password = true,
    database = true,
    socket = true,
    flags = true,
}

-- Accepted `module` spellings, mapped to the driver the wrapper runs. MySQL and MariaDB both connect through the mysqloo binary module.
MARAUTH_DATABASE_MODULES = {
    sqlite = "sqlite",
    mysql = "mysqloo",
    mysqloo = "mysqloo",
    mariadb = "mysqloo",
}

-- Seconds between connection attempts after MySQL refuses or cannot be reached.
MARAUTH_DATABASE_RETRY_SECONDS = 15

--- Returns the configured table prefix (e.g. "marauth", "marauth_hl2rp").
---@realm server
---@return string
function marauth.database:GetPrefix()
    local prefix = MARAUTH_CONFIG_DATABASE and MARAUTH_CONFIG_DATABASE.prefix
    if ( !isstring(prefix) or prefix == "" ) then return "marauth" end

    return prefix
end

--- Resolves a table key to its prefixed table name. Use this everywhere a `marauth.mysql:{Insert,Update,Select,Delete}` call needs a table name, instead of hardcoding `"marauth_<key>"`. Schemas can then redirect their data to a separate set of tables by setting `MARAUTH_CONFIG_DATABASE.prefix`.
---@realm server
---@param key string Short table key ("players", "characters", "inventories", ...).
---@return string name Fully-qualified table name.
function marauth.database:Table(key)
    return self:GetPrefix() .. "_" .. tostring(key)
end

-- Schema definitions for the core `marauth_*` tables live in `sv_schema.lua`.

--- Resolves the live SQL table name from a definition. Definitions may carry either a short `key` (resolved through the prefix) or an explicit fully-qualified `name`; explicit names win so external modules can register tables that don't follow the prefix scheme.
---@realm server
---@param definition table
---@return string|nil
local function resolveTableName(definition)
    if ( !istable(definition) ) then return nil end

    if ( isstring(definition.name) and definition.name != "" ) then
        return definition.name
    end

    if ( isstring(definition.key) and definition.key != "" ) then
        return marauth.database:Table(definition.key)
    end

    return nil
end

--- Resolves the live SQL table name of a definition: its explicit `name`, or its `key` through the prefix.
---@realm server
---@param definition table
---@return string|nil
function marauth.database:ResolveTableName(definition)
    return resolveTableName(definition)
end

--- Reads the longest string each `VARCHAR(n)` column of a definition accepts.
---@realm server
---@param definition table
---@return table limits `{ column = characters }`.
local function readColumnLimits(definition)
    local limits = {}
    local columns = definition.columns or {}

    for i = 1, #columns do
        local name, columnType = columns[i][1], columns[i][2]
        local length = isstring(columnType) and tonumber(string.match(string.upper(columnType), "^%s*VARCHAR%s*%((%d+)%)"))

        if ( isstring(name) and length ) then
            limits[name] = length
        end
    end

    return limits
end

--- Issues a `CREATE TABLE IF NOT EXISTS` query from a table definition.
---@realm server
---@param definition table Definition with `key` (or explicit `name`), `columns`, and optional `primaryKey`.
function marauth.database:CreateTable(definition, callback)
    local resolved = resolveTableName(definition)
    if ( !resolved ) then
        marauth.util:PrintError("CreateTable: Invalid table definition provided")
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    marauth.mysql:SetColumnLimits(resolved, readColumnLimits(definition))

    local query = marauth.mysql:Create(resolved)

    local columns = definition.columns or {}
    for i = 1, #columns do
        local column = columns[i]
        query:Create(column[1], column[2])
    end

    if ( isstring(definition.primaryKey) ) then
        query:PrimaryKey(definition.primaryKey)
    end

    query:Callback(function(result, status)
        if ( !status ) then
            marauth.util:PrintError("Failed to prepare table \"" .. resolved .. "\": " .. tostring(result))
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        marauth.util:PrintSuccess("Database table ready: " .. resolved)
        marauth.database:MigrateTable(definition, callback)
    end)

    query:Execute()
end

--- Sanitizes a column type string for use in `ALTER TABLE ADD COLUMN`. Strips clauses that are only valid on initial CREATE (AUTO_INCREMENT) and removes `NOT NULL` for SQLite additions that lack a DEFAULT, since SQLite rejects NOT NULL adds on tables with existing rows.
---@realm server
---@param columnType string Original column type from the definition
---@param module string Active database module ("sqlite" or "mysqloo")
---@return string Sanitized column type
local function sanitizeAddedColumnType(columnType, module)
    local sanitized = string.gsub(columnType, "[Aa][Uu][Tt][Oo]_[Ii][Nn][Cc][Rr][Ee][Mm][Ee][Nn][Tt]", "")

    if ( module == "sqlite" and !string.find(string.upper(sanitized), "DEFAULT") ) then
        sanitized = string.gsub(sanitized, "[Nn][Oo][Tt]%s+[Nn][Uu][Ll][Ll]", "")
    end

    return string.Trim(sanitized)
end

--- Adds any columns present in the definition that are missing from the live table. Handles schema drift when new columns are appended to a definition after the table has already been created. Called automatically after `CreateTable`.
---@realm server
---@param definition table Definition with `name`, `columns`, and optional `primaryKey`.
function marauth.database:MigrateTable(definition, callback)
    local columns = definition.columns or {}
    if ( #columns == 0 ) then
        if ( isfunction(callback) ) then callback(true) end
        return
    end

    local resolved = resolveTableName(definition)
    if ( !resolved ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local module = marauth.mysql.module
    local introspect

    if ( module == "sqlite" ) then
        introspect = "PRAGMA table_info(`" .. resolved .. "`)"
    else
        introspect = "SHOW COLUMNS FROM `" .. resolved .. "`"
    end

    marauth.mysql:RawQuery(introspect, function(result, status)
        if ( !status or !istable(result) ) then
            if ( isfunction(callback) ) then callback(status != false) end
            return
        end

        local existing = {}
        for i = 1, #result do
            local row = result[i]
            local columnName = row.name or row.Field
            if ( isstring(columnName) ) then
                existing[string.lower(columnName)] = true
            end
        end

        local additions = {}
        for i = 1, #columns do
            local column = columns[i]
            local columnName = column[1]
            local columnType = column[2]

            if ( !isstring(columnName) or !isstring(columnType) ) then continue end
            if ( existing[string.lower(columnName)] ) then continue end

            additions[#additions + 1] = column
        end

        local remaining = #additions
        local bSuccess = true

        if ( remaining == 0 ) then
            if ( isfunction(callback) ) then callback(true) end
            return
        end

        for i = 1, #additions do
            local columnName = additions[i][1]
            local columnType = additions[i][2]

            local addType = sanitizeAddedColumnType(columnType, module)

            local alter = marauth.mysql:Alter(resolved)
            alter:Add(columnName, addType)

            alter:Callback(function(alterResult, alterStatus)
                if ( alterStatus ) then
                    marauth.util:PrintSuccess("Added column \"" .. columnName .. "\" to \"" .. resolved .. "\"")
                else
                    bSuccess = false
                    marauth.util:PrintError("Failed to add column \"" .. columnName .. "\" to \"" .. resolved .. "\": " .. tostring(alterResult))
                end

                remaining = remaining - 1
                if ( remaining == 0 and isfunction(callback) ) then callback(bSuccess) end
            end)

            alter:Execute()
        end
    end)
end

--- Creates and migrates registered tables before publishing database readiness. Fires `OnDatabaseTablesFailed()` instead when any table could not be prepared, because nothing downstream runs in that case and the silence would otherwise be the only symptom.
---@realm server
function marauth.database:SetupTables()
    local remaining = table.Count(self.tables)
    local bSuccess = true

    if ( remaining == 0 ) then
        self.bTablesReady = true
        hook.Run("OnDatabaseTablesReady")
        return
    end

    for _, definition in pairs(self.tables) do
        self:CreateTable(definition, function(ok)
            bSuccess = bSuccess and ok
            remaining = remaining - 1
            if ( remaining != 0 ) then return end

            if ( bSuccess ) then
                marauth.database.bTablesReady = true
                hook.Run("OnDatabaseTablesReady")
            else
                hook.Run("OnDatabaseTablesFailed")
            end
        end)
    end
end

--- Copies the connection keys of one table from `data/marauth/database.json` into `MARAUTH_CONFIG_DATABASE`. Only the keys in `MARAUTH_DATABASE_FILE_KEYS` are read.
---@realm server
---@param source table
local function applyConnectionKeys(source)
    for key in pairs(MARAUTH_DATABASE_FILE_KEYS) do
        if ( source[key] != nil ) then
            MARAUTH_CONFIG_DATABASE[key] = source[key]
        end
    end
end

--- Applies `data/marauth/database.json` over `MARAUTH_CONFIG_DATABASE`, when the server has one: its top-level keys, then the keys of the profile its `profile` names. Sets `self.profile` to that name, or nil when the file names none. Returns whether a file was applied.
---@realm server
---@return boolean
function marauth.database:LoadConnectionFile()
    self.profile = nil

    local contents = marauth.util:ReadJSON(MARAUTH_DATABASE_CONFIG_FILE)
    if ( !istable(contents) ) then return false end

    applyConnectionKeys(contents)

    local name = contents.profile
    if ( !isstring(name) or name == "" ) then return true end

    local profile = istable(contents.profiles) and contents.profiles[name]

    if ( !istable(profile) ) then
        marauth.util:PrintError("Database: data/" .. MARAUTH_DATABASE_CONFIG_FILE .. " picks profile \"" .. name .. "\", but has no such entry under \"profiles\". Using its top-level keys only.")
        return true
    end

    applyConnectionKeys(profile)
    self.profile = name

    return true
end

--- Lists the profile names `data/marauth/database.json` defines, sorted, and the one it picks.
---@realm server
---@return table names
---@return string|nil active
function marauth.database:GetConnectionProfiles()
    local contents = marauth.util:ReadJSON(MARAUTH_DATABASE_CONFIG_FILE)
    local names = {}

    if ( !istable(contents) ) then return names, nil end

    for name, profile in pairs(istable(contents.profiles) and contents.profiles or {}) do
        if ( isstring(name) and istable(profile) ) then
            names[#names + 1] = name
        end
    end

    table.sort(names)

    return names, isstring(contents.profile) and contents.profile or nil
end

--- Points `data/marauth/database.json` at another of its profiles. Takes effect on the next server start or map change, never on the running connection. Returns whether the file was written, and why not.
---@realm server
---@param name string
---@return boolean bSuccess
---@return string|nil reason
function marauth.database:SetConnectionProfile(name)
    local contents = marauth.util:ReadJSON(MARAUTH_DATABASE_CONFIG_FILE)
    if ( !istable(contents) ) then return false, "the server has no data/" .. MARAUTH_DATABASE_CONFIG_FILE end

    if ( !isstring(name) or !istable(contents.profiles) or !istable(contents.profiles[name]) ) then
        return false, "no profile named \"" .. tostring(name) .. "\""
    end

    contents.profile = name

    if ( !marauth.util:WriteJSON(MARAUTH_DATABASE_CONFIG_FILE, contents) ) then
        return false, "could not write data/" .. MARAUTH_DATABASE_CONFIG_FILE
    end

    return true
end

--- Resolves the configured `module` to the driver the wrapper runs: "sqlite" or "mysqloo". Returns nil for a name it does not know.
---@realm server
---@param name any
---@return string|nil
function marauth.database:ResolveModule(name)
    if ( !isstring(name) or name == "" ) then return "sqlite" end

    return MARAUTH_DATABASE_MODULES[string.lower(name)]
end

--- Selects the configured backend and connects to the database. Uses `MARAUTH_CONFIG_DATABASE`, with the server's `data/marauth/database.json` applied over it.
---@realm server
function marauth.database:Initialize()
    local settings = MARAUTH_CONFIG_DATABASE
    if ( !istable(settings) ) then
        marauth.util:PrintError("Database Initialize: MARAUTH_CONFIG_DATABASE is missing or invalid")
        return
    end

    local bFromFile = self:LoadConnectionFile()
    local module = self:ResolveModule(settings.module)

    if ( !module ) then
        marauth.util:PrintError("Database Initialize: unknown database module \"" .. tostring(settings.module) .. "\"; use \"sqlite\" or \"mysql\"")
        return
    end

    marauth.mysql:SetModule(module)
    self.bModuleChosen = true

    if ( module == "sqlite" ) then
        marauth.util:Print("Initializing database using module \"sqlite\"...")
        marauth.mysql:Connect()
        return
    end

    local source = ""

    if ( bFromFile ) then
        source = self.profile and " (profile \"" .. self.profile .. "\" from data/" .. MARAUTH_DATABASE_CONFIG_FILE .. ")" or " (from data/" .. MARAUTH_DATABASE_CONFIG_FILE .. ")"
    end

    marauth.util:Print(string.format("Initializing database using module \"mysqloo\": %s@%s:%s/%s%s...", tostring(settings.username or ""), tostring(settings.host or "127.0.0.1"), tostring(settings.port or 3306), tostring(settings.database or "marauth"), source))

    marauth.mysql:Connect(
        settings.host or "127.0.0.1",
        settings.username or "",
        settings.password or "",
        settings.database or "marauth",
        tonumber(settings.port) or 3306,
        settings.socket,
        settings.flags
    )
end

--- Returns whether the database is currently connected and ready.
---@realm server
---@return boolean
function marauth.database:IsConnected()
    return self.connected == true
end

-- ---------------------------------------------------------------------------
-- Named delegates for the engine-event hooks. Forwarders live in `src/hooks/sv_hooks.lua`.
-- ---------------------------------------------------------------------------

--- Marks the database connected and provisions tables.
---@realm server
function marauth.database:OnConnected()
    self.connected = true
    timer.Remove("marauth.database.retry")

    self:DrainOperations()
    self:SetupTables()
end

--- Marks the database disconnected and reports the error.
---@realm server
---@param err string
function marauth.database:OnConnectionFailed(err)
    self.connected = false
    marauth.util:PrintError("Database connection failed: " .. tostring(err))

    if ( marauth.mysql.module != "mysqloo" ) then return end

    marauth.util:PrintWarning("Retrying the database connection in " .. MARAUTH_DATABASE_RETRY_SECONDS .. " seconds. Nothing is saved or loaded until it connects.")

    timer.Create("marauth.database.retry", MARAUTH_DATABASE_RETRY_SECONDS, 1, function()
        marauth.database:Initialize()
    end)
end

local nextDatabaseTick = 0

--- Drives the bundled wrapper's internal query queue. Throttled by `MARAUTH_CONFIG_DATABASE.thinkInterval` (falling back to `MARAUTH_CONFIG_DATABASE_DEFAULT_THINK` when unset). Fixes a precedence bug in the original `or 1` fallback that errored on a nil interval.
---@realm server
function marauth.database:Tick()
    if ( CurTime() < nextDatabaseTick ) then return end

    local interval = MARAUTH_CONFIG_DATABASE.thinkInterval or MARAUTH_CONFIG_DATABASE_DEFAULT_THINK
    nextDatabaseTick = CurTime() + interval

    if ( istable(marauth.mysql) and isfunction(marauth.mysql.Think) ) then
        marauth.mysql:Think()
    end
end

concommand.Add("marauth_database_profile", function(client, _, arguments)
    if ( IsValid(client) ) then return end

    local name = arguments[1]
    local names, active = marauth.database:GetConnectionProfiles()

    if ( !name ) then
        if ( names[1] == nil ) then
            marauth.util:Print("[database] data/" .. MARAUTH_DATABASE_CONFIG_FILE .. " defines no profiles.")
            return
        end

        marauth.util:Print("[database] Profiles: " .. table.concat(names, ", ") .. ". Picked in the file: " .. tostring(active or "none") .. ". Connected with: " .. tostring(marauth.database.profile or "none") .. ".")
        marauth.util:Print("[database] Usage: marauth_database_profile <name>, then restart the server or change the map.")
        return
    end

    local bSuccess, reason = marauth.database:SetConnectionProfile(name)

    if ( !bSuccess ) then
        marauth.util:PrintError("[database] Could not switch profile: " .. tostring(reason) .. ".")
        return
    end

    marauth.util:PrintSuccess("[database] data/" .. MARAUTH_DATABASE_CONFIG_FILE .. " now picks profile \"" .. name .. "\". Restart the server or change the map to connect to it.")
end)
