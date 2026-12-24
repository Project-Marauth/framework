--- Copies a server's SQLite data (`garrysmod/sv.db`) into the MySQL database it now runs on, so moving a live server to MySQL keeps every player, character, inventory and record. Run from the server console with nobody connected, then restart the map.
---@class marauth.database
marauth.database = marauth.database or {}

-- Rows written per INSERT statement. Each table moves in one transaction made of statements this size.
local IMPORT_ROWS_PER_STATEMENT = 200

--- Lists the columns a SQLite table really has, in table order.
---@realm server
---@param tableName string
---@return table|nil columns Array of column names, or nil when the table cannot be read.
local function readSQLiteColumns(tableName)
    local info = sql.QueryTyped("PRAGMA table_info(`" .. tableName .. "`)")
    if ( !istable(info) ) then return nil end

    local columns = {}

    for i = 1, #info do
        columns[#columns + 1] = info[i].name
    end

    return columns
end

--- Builds the statements that replace a MySQL table's rows with the given rows. A NULL is written as a literal rather than bound, because a nil in the parameter list would end it early.
---@realm server
---@param tableName string
---@param columns table Column names to copy.
---@param rows table Rows from `sql.QueryTyped`, where a NULL column is absent.
---@return table statements `{ sql, parameters }` for `marauth.database:Batch`.
local function buildImportStatements(tableName, columns, rows)
    local statements = {
        { sql = "DELETE FROM `" .. tableName .. "`" },
    }

    local quoted = {}

    for i = 1, #columns do
        quoted[i] = "`" .. columns[i] .. "`"
    end

    local prefix = "INSERT INTO `" .. tableName .. "` (" .. table.concat(quoted, ", ") .. ") VALUES "

    for first = 1, #rows, IMPORT_ROWS_PER_STATEMENT do
        local tuples = {}
        local parameters = {}

        for index = first, math.min(first + IMPORT_ROWS_PER_STATEMENT - 1, #rows) do
            local row = rows[index]
            local values = {}

            for i = 1, #columns do
                local value = row[columns[i]]

                if ( value == nil ) then
                    values[i] = "NULL"
                else
                    values[i] = "?"
                    parameters[#parameters + 1] = value
                end
            end

            tuples[#tuples + 1] = "(" .. table.concat(values, ", ") .. ")"
        end

        statements[#statements + 1] = { sql = prefix .. table.concat(tuples, ", "), parameters = parameters }
    end

    return statements
end

--- Copies one registered table from SQLite into MySQL, replacing whatever MySQL holds for it. Only columns both the SQLite table and the definition have are copied, so legacy columns left in an old SQLite table are dropped.
---@realm server
---@param definition table A registered table definition.
---@param callback fun(name: string, copied: number|nil, reason: string|nil) `copied` is nil when the table failed, and -1 when SQLite has no such table.
function marauth.database:ImportSQLiteTable(definition, callback)
    local tableName = self:ResolveTableName(definition)
    if ( !tableName ) then callback("?", nil, "invalid definition") return end
    if ( !sql.TableExists(tableName) ) then callback(tableName, -1) return end

    local present = {}

    for _, name in ipairs(readSQLiteColumns(tableName) or {}) do
        present[name] = true
    end

    local columns = {}

    for _, column in ipairs(definition.columns or {}) do
        if ( present[column[1]] ) then
            columns[#columns + 1] = column[1]
        end
    end

    if ( #columns == 0 ) then callback(tableName, nil, "no matching columns") return end

    local rows = sql.QueryTyped("SELECT * FROM `" .. tableName .. "`")
    if ( !istable(rows) ) then callback(tableName, nil, sql.LastError() or "could not read the SQLite table") return end

    self:Batch(buildImportStatements(tableName, columns, rows), function(result, bSuccess)
        if ( !bSuccess ) then
            callback(tableName, nil, tostring(result))
            return
        end

        callback(tableName, #rows)
    end)
end

--- Copies every registered table from SQLite into the connected MySQL database, one table per transaction, and prints what moved. Refuses unless the server runs on MySQL, its tables are ready, and no player is connected, because the copy replaces rows the running server has already loaded. Restart the map afterwards so everything is read back from MySQL.
---@realm server
function marauth.database:ImportSQLite()
    if ( marauth.mysql.module != "mysqloo" ) then
        marauth.util:PrintError("[database] Import needs the server to run on MySQL. Set \"module\": \"mysql\" in data/" .. MARAUTH_DATABASE_CONFIG_FILE .. " and restart first.")
        return
    end

    if ( !self.bTablesReady ) then
        marauth.util:PrintError("[database] Import needs the MySQL tables to be ready. Wait for the database to finish connecting.")
        return
    end

    if ( player.GetHumans()[1] ) then
        marauth.util:PrintError("[database] Import replaces live data, so it only runs with nobody connected.")
        return
    end

    if ( self.bImporting ) then
        marauth.util:PrintError("[database] An import is already running.")
        return
    end

    local definitions = {}

    for _, definition in pairs(self.tables) do
        definitions[#definitions + 1] = definition
    end

    table.sort(definitions, function(a, b)
        return tostring(self:ResolveTableName(a)) < tostring(self:ResolveTableName(b))
    end)

    self.bImporting = true

    local index = 0
    local failures = 0
    local total = 0

    local function nextTable()
        index = index + 1

        local definition = definitions[index]
        if ( !definition ) then
            marauth.database.bImporting = false

            if ( failures > 0 ) then
                marauth.util:PrintError(string.format("[database] Import finished with %d failed table(s); %d row(s) copied. Fix the failures and run it again, nothing is lost: SQLite is untouched.", failures, total))
            else
                marauth.util:PrintSuccess(string.format("[database] Import finished: %d row(s) copied. Restart the server now so everything loads from MySQL.", total))
            end

            return
        end

        marauth.database:ImportSQLiteTable(definition, function(name, copied, reason)
            if ( copied == nil ) then
                failures = failures + 1
                marauth.util:PrintError("[database] " .. name .. ": failed, " .. tostring(reason))
            elseif ( copied < 0 ) then
                marauth.util:Print("[database] " .. name .. ": not in SQLite, skipped")
            else
                total = total + copied
                marauth.util:Print("[database] " .. name .. ": " .. copied .. " row(s)")
            end

            nextTable()
        end)
    end

    marauth.util:Print("[database] Importing " .. #definitions .. " table(s) from SQLite into MySQL...")
    nextTable()
end

concommand.Add("marauth_database_import_sqlite", function(client)
    if ( IsValid(client) ) then return end

    marauth.database:ImportSQLite()
end)
