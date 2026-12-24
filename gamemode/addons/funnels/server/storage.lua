--- Where funnels keep what they record: one row per tracked character and account, and one row per milestone each of them has reached. Writes are queued and sent every few seconds in one batch, so recording a milestone never waits on the database. The tables are only registered once the schema turns funnels on, so a schema that never does gets none of them.
---@realm server

local funnels = marauth.funnels

local FLUSH_TIMER = "marauth.funnels.flush"
local FLUSH_INTERVAL = 5
local BUFFER_LIMIT = 20000

-- The tables, by key. A character is filed under its id and an account under its SteamID64; `bFromStart` marks one the addon saw from its first minute, which is what the report counts by default, since one tracked from partway through has already reached things it never saw.
local TABLES = {
    funnels_characters = {
        key = "funnels_characters",
        primaryKey = "id",
        columns = {
            {"id",         "INT NOT NULL"},
            {"steamID64",  "VARCHAR(20) NOT NULL DEFAULT ''"},
            {"createdAt",  "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"bFromStart", "INT NOT NULL DEFAULT 0"},
            {"version",    "VARCHAR(32) NOT NULL DEFAULT ''"},
            {"faction",    "VARCHAR(64) NOT NULL DEFAULT ''"},
            {"playTime",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"lastSeen",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"bStaff",     "INT NOT NULL DEFAULT 0"},
            {"bGone",      "INT NOT NULL DEFAULT 0"},
        },
    },
    funnels_accounts = {
        key = "funnels_accounts",
        primaryKey = "steamID64",
        columns = {
            {"steamID64",  "VARCHAR(20) NOT NULL"},
            {"firstSeen",  "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"bFromStart", "INT NOT NULL DEFAULT 0"},
            {"version",    "VARCHAR(32) NOT NULL DEFAULT ''"},
            {"playTime",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"sessions",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"lastSeen",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"bStaff",     "INT NOT NULL DEFAULT 0"},
        },
    },
    funnels_character_milestones = {
        key = "funnels_character_milestones",
        primaryKey = "id",
        columns = {
            {"id",        "INT NOT NULL AUTO_INCREMENT"},
            {"charID",    "INT NOT NULL DEFAULT 0"},
            {"milestone", "VARCHAR(128) NOT NULL DEFAULT ''"},
            {"playTime",  "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"reachedAt", "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"version",   "VARCHAR(32) NOT NULL DEFAULT ''"},
            {"count",     "INT NOT NULL DEFAULT 1"},
            {"bExcluded", "INT NOT NULL DEFAULT 0"},
        },
    },
    funnels_account_milestones = {
        key = "funnels_account_milestones",
        primaryKey = "id",
        columns = {
            {"id",        "INT NOT NULL AUTO_INCREMENT"},
            {"steamID64", "VARCHAR(20) NOT NULL DEFAULT ''"},
            {"milestone", "VARCHAR(128) NOT NULL DEFAULT ''"},
            {"playTime",  "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"reachedAt", "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
            {"version",   "VARCHAR(32) NOT NULL DEFAULT ''"},
            {"count",     "INT NOT NULL DEFAULT 1"},
            {"bExcluded", "INT NOT NULL DEFAULT 0"},
        },
    },
}

funnels.queue = funnels.queue or {}
funnels.bReady = funnels.bReady or false

--- Whether funnels are on and their tables are open, so recording can go ahead.
---@realm server
---@return boolean
function funnels:IsActive()
    return self.bReady == true and self:IsEnabled()
end

--- The live name of one of the addon's tables.
---@realm server
---@param key string A key of `TABLES`, without the prefix.
---@return string name
function funnels:Table(key)
    return marauth.database:Table(key)
end

--- Registers the tables so the database creates them. At boot that is all it takes, since `marauth.database:Initialize` runs after the schema has loaded; when funnels are turned on in a running server the tables are created here and now.
---@realm server
function funnels:OpenStorage()
    for key, definition in pairs(TABLES) do
        marauth.database.tables[key] = definition
    end

    if ( self.bReady or self.bOpening or !marauth.database.bTablesReady ) then return end

    self.bOpening = true

    local remaining = table.Count(TABLES)
    local bSuccess = true

    for _, definition in pairs(TABLES) do
        marauth.database:CreateTable(definition, function(ok)
            bSuccess = bSuccess and ok != false
            remaining = remaining - 1
            if ( remaining > 0 ) then return end

            funnels.bOpening = false

            if ( bSuccess ) then
                funnels:OnStorageReady()
            end
        end)
    end
end

--- Issues one index creation, only when it is not already there. SQLite takes `IF NOT EXISTS`; MySQL has no such clause, so it is asked first.
---@realm server
---@param name string Index name.
---@param tableName string Fully-qualified table name.
---@param columns string Parenthesised column list.
local function ensureIndex(name, tableName, columns)
    if ( marauth.mysql.module != "mysqloo" ) then
        marauth.mysql:RawQuery("CREATE INDEX IF NOT EXISTS " .. name .. " ON " .. tableName .. " " .. columns)
        return
    end

    marauth.mysql:RawQuery("SHOW INDEX FROM " .. tableName .. " WHERE Key_name = '" .. name .. "'", function(result, status)
        if ( status == false ) then return end
        if ( istable(result) and #result > 0 ) then return end

        marauth.mysql:RawQuery("CREATE INDEX " .. name .. " ON " .. tableName .. " " .. columns)
    end)
end

--- Adds the indexes the report and the per-subject loads read through.
---@realm server
function funnels:EnsureIndexes()
    local characters = self:Table("funnels_character_milestones")
    local accounts = self:Table("funnels_account_milestones")

    ensureIndex("idx_" .. characters .. "_subject", characters, "(charID)")
    ensureIndex("idx_" .. characters .. "_milestone", characters, "(milestone)")
    ensureIndex("idx_" .. accounts .. "_subject", accounts, "(steamID64)")
    ensureIndex("idx_" .. accounts .. "_milestone", accounts, "(milestone)")
end

--- Opens for business: indexes, then whatever queued meanwhile, then everyone already on the server.
---@realm server
function funnels:OnStorageReady()
    if ( self.bReady ) then return end

    self:EnsureIndexes()
    self.bReady = true
    self:Flush()

    for _, client in player.Iterator() do
        if ( client:IsBot() ) then continue end

        self:TrackAccount(client)

        local character = client:GetCharacter()
        if ( istable(character) ) then
            self:TrackCharacter(character)
        end
    end

    marauth.util:Print("[funnels] Recording milestones under balance version " .. self:GetVersion() .. ".")
end

--- Queues one write for the next batch. The oldest is dropped past `BUFFER_LIMIT`, which only a database that has stopped answering could reach.
---@realm server
---@param sql string Statement with `?` placeholders.
---@param parameters table Bound values, in order.
function funnels:Queue(sql, parameters)
    if ( #self.queue >= BUFFER_LIMIT ) then
        table.remove(self.queue, 1)
    end

    self.queue[#self.queue + 1] = { sql = sql, parameters = parameters }
end

--- Sends everything waiting in one batch. Batches go through the framework's one connection in the order they were issued, so a read issued after a flush always sees what the flush wrote.
---@realm server
function funnels:Flush()
    if ( !self.bReady or #self.queue == 0 ) then return end

    local statements = self.queue
    self.queue = {}

    marauth.database:Batch(statements, function(_, bSuccess)
        if ( !bSuccess ) then
            marauth.util:PrintWarning("[funnels] " .. #statements .. " writes could not be saved; those milestones are lost.")
        end
    end)
end

--- Runs a read and hands back its rows, or an empty list when it failed.
---@realm server
---@param sql string Statement with `?` placeholders.
---@param parameters table Bound values, in order.
---@param callback fun(rows: table, bSuccess: boolean)
function funnels:Select(sql, parameters, callback)
    marauth.mysql:RawQuery(sql, function(result, status)
        local bSuccess = status != false
        if ( !bSuccess ) then
            marauth.util:PrintWarning("[funnels] A read failed: " .. tostring(result))
        end

        callback(( bSuccess and istable(result) ) and result or {}, bSuccess)
    end, nil, parameters or {})
end

hook.Add("OnDatabaseTablesReady", "marauth.funnels.ready", function()
    if ( !funnels:IsEnabled() or !marauth.database.tables.funnels_characters ) then return end

    funnels:OnStorageReady()
end)

hook.Add("ShutDown", "marauth.funnels.finish", function()
    if ( !funnels.bReady ) then return end

    funnels:SaveEveryone()
    funnels:Flush()
    marauth.database:FinishPending()
end)

timer.Create(FLUSH_TIMER, FLUSH_INTERVAL, 0, function()
    funnels:Flush()
end)
