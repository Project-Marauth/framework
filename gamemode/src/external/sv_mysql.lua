-- Credits @ https://github.com/alexgrist/GLua-MySQL-Wrapper/blob/master/mysql.lua

--[[
    The MIT License (MIT)

    Copyright (c) 2014 Alex Grist-Hucker

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.

    mysql - 1.0.3
    A simple MySQL wrapper for Garry's Mod.

    Alexander Grist-Hucker
    http://www.alexgrist.com
--]]

-- sql.QueryTyped support added by bloodycop6385

mysql = mysql or {
    module = "sqlite"
}

local QueueTable = {}
local tostring = tostring
local table = table

--[[
    Replacement tables
--]]

local Replacements = {
    sqlite = {
        Create = {
            {"UNSIGNED ", ""},
            {"NOT NULL AUTO_INCREMENT", ""}, -- assuming primary key
            {"AUTO_INCREMENT", ""},
            {"INT%(%d*%)", "INTEGER"},
            {"INT ", "INTEGER"}
        }
    },
    -- A bare TEXT column holds 64 KB on MySQL and MariaDB, where SQLite has no limit, so JSON blobs move up to MEDIUMTEXT (16 MB) instead of being cut off.
    mysqloo = {
        Create = {
            {"%f[%w][Tt][Ee][Xx][Tt]%f[%W]", "MEDIUMTEXT"}
        }
    }
}

-- Table options appended to every CREATE TABLE on MySQL, so the tables store full UTF-8 whatever the database's own default is. The collation ignores case, so LIKE searches keep matching the way SQLite's do; equality ignores case and accents too, which SQLite's does not.
local MYSQL_TABLE_OPTIONS = " ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"

-- The longest string each column accepts, keyed by table name and then column name. Filled from the table definitions by `mysql:SetColumnLimits`.
local ColumnLimits = {}

--[[
    Phrases
--]]

local MODULE_NOT_EXIST = "[mysql] The %s module does not exist!\n"

--[[
    Begin Query Class.
--]]

local QUERY_CLASS = {}
QUERY_CLASS.__index = QUERY_CLASS

-- Cuts a string down to the length its column declares, counting characters the way MySQL does. MySQL in strict mode rejects the whole write when one string is too long and SQLite never checks, so a value that always fit on SQLite would otherwise lose its row on MySQL. Values for unknown columns pass through untouched.
local function ClampValue(tableName, key, value)
    local limits = ColumnLimits[tableName]
    local limit = limits and limits[key]

    if (!limit or !isstring(value) or #value <= limit) then
        return value
    end

    local characters = 0

    for index = 1, #value do
        local byte = string.byte(value, index)

        if (byte < 0x80 or byte >= 0xC0) then
            characters = characters + 1

            if (characters > limit) then
                return string.sub(value, 1, index - 1)
            end
        end
    end

    return value
end

function QUERY_CLASS:New(tableName, queryType)
    local newObject = setmetatable({}, QUERY_CLASS)
        newObject.queryType = queryType
        newObject.tableName = tableName
        newObject.selectList = {}
        newObject.insertList = {}
        newObject.updateList = {}
        newObject.createList = {}
        newObject.whereList = {}
        newObject.orderByList = {}
    return newObject
end

function QUERY_CLASS:Escape(text)
    return mysql:Escape(tostring(text))
end

function QUERY_CLASS:ForTable(tableName)
    self.tableName = tableName
end

function QUERY_CLASS:Where(key, value)
    self:WhereEqual(key, value)
end

function QUERY_CLASS:WhereEqual(key, value)
    if value == nil then
        -- Use IS NULL when value is nil; no bound parameter
        self.whereList[#self.whereList + 1] = {"`" .. key .. "` IS NULL", {}}
    else
        self.whereList[#self.whereList + 1] = {"`" .. key .. "` = ?", value}
    end
end

function QUERY_CLASS:WhereNotEqual(key, value)
    if value == nil then
        -- Use IS NOT NULL when value is nil; no bound parameter
        self.whereList[#self.whereList + 1] = {"`" .. key .. "` IS NOT NULL", {}}
    else
        self.whereList[#self.whereList + 1] = {"`" .. key .. "` != ?", value}
    end
end

function QUERY_CLASS:WhereLike(key, value, format)
    format = format or "%%%s%%"
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` LIKE ?", string.format(format, value)}
end

function QUERY_CLASS:WhereNotLike(key, value, format)
    format = format or "%%%s%%"
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` NOT LIKE ?", string.format(format, value)}
end

function QUERY_CLASS:WhereGT(key, value)
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` > ?", value}
end

function QUERY_CLASS:WhereLT(key, value)
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` < ?", value}
end

function QUERY_CLASS:WhereGTE(key, value)
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` >= ?", value}
end

function QUERY_CLASS:WhereLTE(key, value)
    self.whereList[#self.whereList + 1] = {"`" .. key .. "` <= ?", value}
end

function QUERY_CLASS:WhereIn(key, value)
    value = istable(value) and value or {value}

    local placeholders = {}
    for i = 1, #value do
        placeholders[i] = "?"
    end

    self.whereList[#self.whereList + 1] = {"`" .. key .. "` IN (" .. table.concat(placeholders, ", ") .. ")", value}
end

function QUERY_CLASS:OrderByDesc(key)
    self.orderByList[#self.orderByList + 1] = "`" .. key .. "` DESC"
end

function QUERY_CLASS:OrderByAsc(key)
    self.orderByList[#self.orderByList + 1] = "`" .. key .. "` ASC"
end

function QUERY_CLASS:Callback(queryCallback)
    self.callback = queryCallback
end

function QUERY_CLASS:Select(fieldName)
    self.selectList[#self.selectList + 1] = "`" .. fieldName .. "`"
end

function QUERY_CLASS:Insert(key, value)
    self.insertList[#self.insertList + 1] = {"`" .. key .. "`", ClampValue(self.tableName, key, value)}
end

function QUERY_CLASS:Update(key, value)
    self.updateList[#self.updateList + 1] = {"`" .. key .. "`", ClampValue(self.tableName, key, value)}
end

function QUERY_CLASS:Create(key, value)
    self.createList[#self.createList + 1] = {"`" .. key .. "`", value}
end

function QUERY_CLASS:Add(key, value)
    self.add = {"`" .. key .. "`", value}
end

function QUERY_CLASS:Drop(key)
    self.drop = "`" .. key .. "`"
end

function QUERY_CLASS:PrimaryKey(key)
    self.primaryKey = "`" .. key .. "`"
end

function QUERY_CLASS:Limit(value)
    self.limit = value
end

function QUERY_CLASS:Offset(value)
    self.offset = value
end

-- True for a TEXT or BLOB column type. MySQL only takes a default on those as an expression, so `ApplyQueryReplacements` turns `DEFAULT '{}'` into `DEFAULT ('{}')` for them; MariaDB accepts both forms.
local function IsLargeObjectType(columnType)
    local upper = string.upper(columnType)

    return string.find(upper, "TEXT", 1, true) != nil or string.find(upper, "BLOB", 1, true) != nil
end

local function ApplyQueryReplacements(mode, query)
    if (!Replacements[mysql.module]) then
        return query
    end

    local result = query
    local entries = Replacements[mysql.module][mode] or {}

    for i = 1, #entries do
        result = string.gsub(result, entries[i][1], entries[i][2])
    end

    if (mysql.module == "mysqloo" and mode == "Create" and IsLargeObjectType(result)) then
        result = string.gsub(result, "([Dd][Ee][Ff][Aa][Uu][Ll][Tt]%s+)('[^']*')", "%1(%2)")
    end

    return result
end

local function BuildSelectQuery(queryObj)
    local queryString = {"SELECT"}
    local parameters = {}

    if (!istable(queryObj.selectList) or #queryObj.selectList == 0) then
        queryString[#queryString + 1] = " *"
    else
        queryString[#queryString + 1] = " " .. table.concat(queryObj.selectList, ", ")
    end

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " FROM `" .. queryObj.tableName .. "` "
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    if (istable(queryObj.whereList) and #queryObj.whereList > 0) then
        local whereStrings = {}
        queryString[#queryString + 1] = " WHERE "

        for i = 1, #queryObj.whereList do
            local whereClause = queryObj.whereList[i]
            whereStrings[#whereStrings + 1] = whereClause[1]

            if (istable(whereClause[2])) then
                -- Handle IN clauses with multiple values
                for j = 1, #whereClause[2] do
                    parameters[#parameters + 1] = whereClause[2][j]
                end
            else
                parameters[#parameters + 1] = whereClause[2]
            end
        end

        queryString[#queryString + 1] = table.concat(whereStrings, " AND ")
    end

    if (istable(queryObj.orderByList) and #queryObj.orderByList > 0) then
        queryString[#queryString + 1] = " ORDER BY "
        queryString[#queryString + 1] = table.concat(queryObj.orderByList, ", ")
    end

    if (isnumber(queryObj.limit)) then
        queryString[#queryString + 1] = " LIMIT "
        queryString[#queryString + 1] = queryObj.limit
    end

    if (isnumber(queryObj.offset)) then
        queryString[#queryString + 1] = " OFFSET "
        queryString[#queryString + 1] = queryObj.offset
    end

    return table.concat(queryString), parameters
end

-- True when a raw query string is an insert. Only an insert has a meaningful `last_insert_rowid()`, and on SQLite fetching it costs a second synchronous query - so asking for it after every CREATE, PRAGMA, SELECT and UPDATE doubled the query count of the whole boot sequence and of every save. BuildInsertQuery below emits "INSERT INTO", "INSERT OR IGNORE INTO" and "INSERT IGNORE INTO", so the prefix is enough to tell them apart.
local function IsInsertQuery(query)
    return isstring(query) and string.upper(string.sub(string.Trim(query), 1, 6)) == "INSERT"
end

local function BuildInsertQuery(queryObj, bIgnore)
    local suffix = (bIgnore and (mysql.module == "sqlite" and "INSERT OR IGNORE INTO" or "INSERT IGNORE INTO") or "INSERT INTO")
    local queryString = {suffix}
    local keyList = {}
    local valueList = {}
    local parameters = {}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    for i = 1, #queryObj.insertList do
        local col = queryObj.insertList[i][1]
        local val = queryObj.insertList[i][2]
        keyList[#keyList + 1] = col
        if val == nil then
            valueList[#valueList + 1] = "NULL"
        else
            valueList[#valueList + 1] = "?"
            parameters[#parameters + 1] = val
        end
    end

    if (#keyList == 0) then
        return
    end

    queryString[#queryString + 1] = " (" .. table.concat(keyList, ", ") .. ")"
    queryString[#queryString + 1] = " VALUES (" .. table.concat(valueList, ", ") .. ")"

    return table.concat(queryString), parameters
end

local function BuildUpdateQuery(queryObj)
    local queryString = {"UPDATE"}
    local parameters = {}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    if (istable(queryObj.updateList) and #queryObj.updateList > 0) then
        local updateList = {}
        queryString[#queryString + 1] = " SET"

        for i = 1, #queryObj.updateList do
            local col = queryObj.updateList[i][1]
            local val = queryObj.updateList[i][2]
            if val == nil then
                updateList[#updateList + 1] = col .. " = NULL"
            else
                updateList[#updateList + 1] = col .. " = ?"
                parameters[#parameters + 1] = val
            end
        end

        queryString[#queryString + 1] = " " .. table.concat(updateList, ", ")
    end

    if (istable(queryObj.whereList) and #queryObj.whereList > 0) then
        local whereStrings = {}
        queryString[#queryString + 1] = " WHERE "

        for i = 1, #queryObj.whereList do
            local whereClause = queryObj.whereList[i]
            whereStrings[#whereStrings + 1] = whereClause[1]

            if (istable(whereClause[2])) then
                -- Handle IN clauses and nil-aware empty parameter sets
                for j = 1, #whereClause[2] do
                    parameters[#parameters + 1] = whereClause[2][j]
                end
            elseif (whereClause[2] != nil) then
                parameters[#parameters + 1] = whereClause[2]
            end
        end

        queryString[#queryString + 1] = table.concat(whereStrings, " AND ")
    end

    if (isnumber(queryObj.offset)) then
        queryString[#queryString + 1] = " OFFSET "
        queryString[#queryString + 1] = queryObj.offset
    end

    return table.concat(queryString), parameters
end

local function BuildDeleteQuery(queryObj)
    local queryString = {"DELETE FROM"}
    local parameters = {}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    if (istable(queryObj.whereList) and #queryObj.whereList > 0) then
        local whereStrings = {}
        queryString[#queryString + 1] = " WHERE "

        for i = 1, #queryObj.whereList do
            local whereClause = queryObj.whereList[i]
            whereStrings[#whereStrings + 1] = whereClause[1]

            if (istable(whereClause[2])) then
                -- Handle IN clauses with multiple values
                for j = 1, #whereClause[2] do
                    parameters[#parameters + 1] = whereClause[2][j]
                end
            else
                parameters[#parameters + 1] = whereClause[2]
            end
        end

        queryString[#queryString + 1] = table.concat(whereStrings, " AND ")
    end

    if (isnumber(queryObj.limit)) then
        queryString[#queryString + 1] = " LIMIT "
        queryString[#queryString + 1] = queryObj.limit
    end

    return table.concat(queryString), parameters
end

local function BuildDropQuery(queryObj)
    local queryString = {"DROP TABLE"}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    return table.concat(queryString), {}
end

local function BuildTruncateQuery(queryObj)
    local queryString = {"TRUNCATE TABLE"}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    return table.concat(queryString), {}
end

local function BuildCreateQuery(queryObj)
    local queryString = {"CREATE TABLE IF NOT EXISTS"}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    queryString[#queryString + 1] = " ("

    if (istable(queryObj.createList) and #queryObj.createList > 0) then
        local createList = {}

        for i = 1, #queryObj.createList do
            createList[#createList + 1] = queryObj.createList[i][1] .. " " .. ApplyQueryReplacements("Create", queryObj.createList[i][2])
        end

        queryString[#queryString + 1] = " " .. table.concat(createList, ", ")
    end

    if (isstring(queryObj.primaryKey)) then
        queryString[#queryString + 1] = ", PRIMARY KEY"
        queryString[#queryString + 1] = " (" .. queryObj.primaryKey .. ")"
    end

    queryString[#queryString + 1] = " )"

    if (mysql.module == "mysqloo") then
        queryString[#queryString + 1] = MYSQL_TABLE_OPTIONS
    end

    return table.concat(queryString), {}
end

local function BuildAlterQuery(queryObj)
    local queryString = {"ALTER TABLE"}

    if (isstring(queryObj.tableName)) then
        queryString[#queryString + 1] = " `" .. queryObj.tableName .. "`"
    else
        ErrorNoHalt("[mysql] No table name specified!\n")
        return
    end

    if (istable(queryObj.add)) then
        queryString[#queryString + 1] = " ADD " .. queryObj.add[1] .. " " .. ApplyQueryReplacements("Create", queryObj.add[2])
    elseif (isstring(queryObj.drop)) then
        if (mysql.module == "sqlite") then
            ErrorNoHalt("[mysql] Cannot drop columns in sqlite!\n")
            return
        end

        queryString[#queryString + 1] = " DROP COLUMN " .. queryObj.drop
    end

    return table.concat(queryString), {}
end

function QUERY_CLASS:Execute(bQueueQuery)
    local queryString = nil
    local parameters = nil
    local queryType = string.lower(self.queryType)

    if (queryType == "select") then
        queryString, parameters = BuildSelectQuery(self)
    elseif (queryType == "insert") then
        queryString, parameters = BuildInsertQuery(self)
    elseif (queryType == "insert ignore") then
        queryString, parameters = BuildInsertQuery(self, true)
    elseif (queryType == "update") then
        queryString, parameters = BuildUpdateQuery(self)
    elseif (queryType == "delete") then
        queryString, parameters = BuildDeleteQuery(self)
    elseif (queryType == "drop") then
        queryString, parameters = BuildDropQuery(self)
    elseif (queryType == "truncate") then
        queryString, parameters = BuildTruncateQuery(self)
    elseif (queryType == "create") then
        queryString, parameters = BuildCreateQuery(self)
    elseif (queryType == "alter") then
        queryString, parameters = BuildAlterQuery(self)
    end

    if (isstring(queryString)) then
        if (!bQueueQuery) then
            return mysql:RawQuery(queryString, self.callback, nil, parameters)
        else
            return mysql:Queue(queryString, self.callback, parameters)
        end
    end
end

--[[
    End Query Class.
--]]

function mysql:Select(tableName)
    return QUERY_CLASS:New(tableName, "SELECT")
end

function mysql:Insert(tableName)
    return QUERY_CLASS:New(tableName, "INSERT")
end

function mysql:InsertIgnore(tableName)
    return QUERY_CLASS:New(tableName, "INSERT IGNORE")
end

function mysql:Update(tableName)
    return QUERY_CLASS:New(tableName, "UPDATE")
end

function mysql:Delete(tableName)
    return QUERY_CLASS:New(tableName, "DELETE")
end

function mysql:Drop(tableName)
    return QUERY_CLASS:New(tableName, "DROP")
end

function mysql:Truncate(tableName)
    return QUERY_CLASS:New(tableName, "TRUNCATE")
end

function mysql:Create(tableName)
    return QUERY_CLASS:New(tableName, "CREATE")
end

function mysql:Alter(tableName)
    return QUERY_CLASS:New(tableName, "ALTER")
end

local UTF8MB4 = "ALTER DATABASE `%s` CHARACTER SET = utf8mb4 COLLATE = utf8mb4_unicode_ci"

-- Loads the mysqloo binary module on first use. Returns false with the reason when `garrysmod/lua/bin` has no build of it for this server, instead of throwing out of the gamemode's Initialize.
local function LoadMySQLOO()
    if (istable(mysqloo)) then return true end

    local bLoaded, reason = pcall(require, "mysqloo")
    if (bLoaded and istable(mysqloo)) then return true end

    return false, tostring(reason or string.format(MODULE_NOT_EXIST, "mysqloo"))
end

-- A function to connect to the MySQL database.
function mysql:Connect(host, username, password, database, port, socket, flags)
    port = port or 3306

    if (self.module == "mysqloo") then
        local bLoaded, reason = LoadMySQLOO()
        if (!bLoaded) then
            mysql:OnConnectionFailed("The mysqloo module could not be loaded: " .. reason)
            return
        end

        if (self.connection and self.bConnected) then
            return
        end

        self.bConnected = false

        local clientFlag = flags or 0

        if (!isstring(socket)) then
            self.connection = mysqloo.connect(host, username, password, database, port)
        else
            self.connection = mysqloo.connect(host, username, password, database, port, socket, clientFlag)
        end

        self.connection.onConnected = function(connection)
            local bCharsetCall, success, error_message = pcall(connection.setCharacterSet, connection, "utf8mb4")

            if (!bCharsetCall or !success) then
                ErrorNoHalt("Failed to set MySQL encoding!\n")
                ErrorNoHalt(tostring(error_message or success) .. "\n")
            end

            self.bConnected = true
            self:RawQuery(string.format(UTF8MB4, database))

            mysql:OnConnected()
        end

        self.connection.onConnectionFailed = function(_, errorText)
            self.bConnected = false
            mysql:OnConnectionFailed(errorText)
        end

        self.connection:connect()

        timer.Create("mysql.KeepAlive", 300, 0, function()
            if (self.connection and self.bConnected) then
                self.connection:ping()
            end
        end)
    elseif (self.module == "sqlite") then
        mysql:OnConnected()
    end
end

-- Records the longest string each column of a table accepts, as `{ column = characters }`. Insert and Update queries built for that table cut longer strings down to fit.
function mysql:SetColumnLimits(tableName, limits)
    ColumnLimits[tableName] = istable(limits) and limits or nil
end

-- Renders a number as SQL. `tostring` keeps only 14 significant digits and writes large values in exponent form, so whole numbers are printed in full and fractions with every digit a double carries. NaN and infinity have no SQL form and are written as NULL.
local function NumberLiteral(val)
    if (val != val or val == math.huge or val == -math.huge) then
        return "NULL"
    end

    if (val == math.floor(val) and math.abs(val) < 2 ^ 63) then
        return string.format("%.0f", val)
    end

    return string.format("%.17g", val)
end

-- Renders one bound parameter as the SQL literal that replaces its placeholder. Tables are serialised to JSON, numbers and booleans are emitted bare, and everything else is escaped by the driver and quoted.
local function ToLiteral(self, val)
    if (val == nil) then
        return "NULL"
    elseif (istable(val)) then
        -- Serialize tables to JSON for safe binding
        local ok, json = pcall(util.TableToJSON, val)
        json = ok and json or "{}"
        return "'" .. self:Escape(json) .. "'"
    elseif (isnumber(val)) then
        return NumberLiteral(val)
    elseif (isbool(val)) then
        return val and "1" or "0"
    end

    return "'" .. self:Escape(tostring(val)) .. "'"
end

-- Substitutes bound parameters into a query in a single left-to-right pass, copying the text between placeholders verbatim and never rescanning what it has already emitted. The repeated `string.gsub(query, "%?", replacement, 1)` this replaces was wrong twice over: gsub treats `%` in a replacement as a capture reference, so any value containing one either raised "invalid use of '%' in replacement string" or silently substituted part of the match; and because each pass re-scanned the whole query, a value containing a `?` became the target of the next parameter, which closed its own quoted literal early and handed the remainder of that second value to the parser as SQL. Character names, chat lines and search terms all reach this function, so that was a live injection path on any mysqloo server. Surplus placeholders are left in place so an arity mismatch fails loudly at the server instead of quietly binding NULL.
local function BindParameters(self, query, parameters)
    local count = #parameters
    if (count < 1) then return query end

    local out = {}
    local index = 1
    local cursor = 1

    while (index <= count) do
        local at = string.find(query, "?", cursor, true)
        if (at == nil) then break end

        out[#out + 1] = string.sub(query, cursor, at - 1)
        out[#out + 1] = ToLiteral(self, parameters[index])

        index = index + 1
        cursor = at + 1
    end

    out[#out + 1] = string.sub(query, cursor)

    return table.concat(out)
end

-- Shapes a mysqloo result the way the SQLite branch answers the same call, because every caller was written against SQLite. With bound parameters SQLite uses `sql.QueryTyped`, which already matches mysqloo: typed values and an empty table for no rows. Without them it uses `sql.Query`, which returns every value as a string and nil instead of an empty table, so those results are converted to match.
local function ShapeResult(result, bBound)
    if (bBound or !istable(result)) then return result end
    if (result[1] == nil) then return nil end

    for i = 1, #result do
        local row = result[i]

        for key, value in pairs(row) do
            if (!isstring(value)) then
                row[key] = tostring(value)
            end
        end
    end

    return result
end

-- Builds an unstarted mysqloo query with its parameters bound. Returns nil and the reason when binding fails, which happens when the connection is down and the driver cannot escape a string.
function mysql:BuildQuery(query, parameters)
    if (!self.connection) then
        return nil, "Not connected to the database"
    end

    if (istable(parameters) and parameters[1] != nil) then
        local bBound, bound = pcall(BindParameters, self, query, parameters)
        if (!bBound) then return nil, tostring(bound) end

        query = bound
    end

    local queryObj = self.connection:query(query)
    queryObj:setOption(mysqloo.OPTION_NAMED_FIELDS)

    return queryObj
end

-- A function to query the MySQL database.
function mysql:RawQuery(query, callback, flags, ...)
    if (self.module == "mysqloo") then
        local parameters = {...}

        -- If first parameter is a table, use it as the parameter list
        if (istable(parameters[1])) then
            parameters = parameters[1]
        end

        local bBound = istable(parameters) and parameters[1] != nil
        local queryObj, reason = self:BuildQuery(query, bBound and parameters or nil)

        if (!queryObj) then
            ErrorNoHalt(string.format("[mysql] MySQL Query Error!\nQuery: %s\n%s\n", query, reason))

            if (callback) then
                local bStatus, value = pcall(callback, reason, false, nil)

                if (!bStatus) then
                    ErrorNoHalt(string.format("[mysql] MySQL Callback Error!\n%s\n", value))
                end
            end

            return
        end

        queryObj.onSuccess = function(q, result)
            if (callback) then
                local bStatus, value = pcall(callback, ShapeResult(result, bBound), true, tonumber(q:lastInsert()))

                if (!bStatus) then
                    ErrorNoHalt(string.format("[mysql] MySQL Callback Error!\n%s\n", value))
                else
                    marauth.util:PrintDebug(color_success, string.format("[mysql] Query Success: %s\n", query))
                end
            end
        end

        queryObj.onError = function(q, errorText)
            ErrorNoHalt(string.format("[mysql] MySQL Query Error!\nQuery: %s\n%s\n", query, errorText))

            if (callback) then
                local bStatus, value = pcall(callback, errorText, false, nil)

                if (!bStatus) then
                    ErrorNoHalt(string.format("[mysql] MySQL Callback Error!\n%s\n", value))
                end
            end

            marauth.util:PrintDebug(color_warning, string.format("[mysql] Query Failed: %s\n", query))
        end

        queryObj:start()

        return queryObj
    elseif (self.module == "sqlite") then
        local result = nil
        local parameters = {...}

        -- If first parameter is a table, use it as the parameter list
        if (istable(parameters[1])) then
            parameters = parameters[1]
        end

        if (istable(parameters) and parameters[1] != nil ) then
            -- Coerce unsupported types for SQLite bindings
            for i = 1, #parameters do
                local v = parameters[i]
                if (istable(v)) then
                    local ok, json = pcall(util.TableToJSON, v)
                    parameters[i] = ok and json or "{}"
                elseif (isbool(v)) then
                    parameters[i] = v == true and 1 or 0
                elseif (isfunction(v) or isentity(v) or isvector(v) or isangle(v)) then
                    -- Fallback: stringify complex types
                    parameters[i] = tostring(v)
                end
            end

            -- Use sql.QueryTyped with proper parameter expansion
            result = sql.QueryTyped(query, unpack(parameters))
        else
            result = sql.Query(query)
        end

        if (result == false) then
            local errorMsg = sql.LastError() or "Unknown SQL error"
            ErrorNoHalt(string.format("[mysql] SQL Query Error!\nQuery: %s\n%s\n", query, errorMsg))

            -- Fire the callback with status=false so async chains (CreateRecord, EnsureRecord coalescing, etc.) can unwind their pending state instead of leaking forever. Callers already check `status == false`.
            if (callback) then
                local bStatus, value = pcall(callback, errorMsg, false, nil)
                if (!bStatus) then
                    ErrorNoHalt(string.format("[mysql] SQL Callback Error!\n%s\n", value))
                end
            end
            return
        else
            if (callback) then
                local lastInsertID = nil

                if (IsInsertQuery(query)) then
                    lastInsertID = tonumber(sql.QueryValue("SELECT last_insert_rowid()"))
                end

                local bStatus, value = pcall(callback, result, true, lastInsertID)

                if (!bStatus) then
                    ErrorNoHalt(string.format("[mysql] SQL Callback Error!\n%s\n", value))
                else
                    marauth.util:PrintDebug(color_success, string.format("[mysql] Query Success: %s\n", query))
                end
            end
        end
    else
        ErrorNoHalt(string.format("[mysql] Unsupported module \"%s\"!\n", self.module))
    end
end

-- A function to add a query to the queue.
function mysql:Queue(queryString, callback, parameters)
    if (isstring(queryString)) then
        QueueTable[#QueueTable + 1] = {queryString, callback, parameters}
    end
end

-- A function to escape a string for MySQL.
function mysql:Escape(text)
    if (self.module == "mysqloo") then
        if (!self.connection) then
            error("[mysql] Cannot escape a string before the database connection exists")
        end

        return self.connection:escape(text)
    else
        -- Use SQLite's quote() via sql.QueryTyped and strip surrounding quotes
        local ok, res = pcall(function()
            return sql.QueryTyped("SELECT quote(?) AS v", tostring(text))
        end)

        if ok and istable(res) and res[1] and res[1].v then
            local quoted = res[1].v
            if quoted == "NULL" then return "NULL" end
            if string.sub(quoted, 1, 1) == "'" and string.sub(quoted, -1) == "'" then
                return string.sub(quoted, 2, -2)
            end
            return quoted
        end

        return tostring(text)
    end
end

-- A function to disconnect from the MySQL database.
function mysql:Disconnect()
    if (self.connection and self.module == "mysqloo" ) then
        self.connection:disconnect(true)
    end
end

function mysql:Think()
    if (#QueueTable > 0 and istable(QueueTable[1])) then
        local queueObj = QueueTable[1]
        local queryString = queueObj[1]
        local callback = queueObj[2]
        local parameters = queueObj[3]

        if (isstring(queryString)) then
            self:RawQuery(queryString, callback, nil, parameters)
        end

        table.remove(QueueTable, 1)
    end
end

-- A function to set the module that should be used.
function mysql:SetModule(moduleName)
    self.module = moduleName
end

-- Called when the database connects sucessfully.
function mysql:OnConnected()
    MsgC(Color(25, 235, 25), "[mysql] Connected to the database!\n")

    hook.Run("DatabaseConnected")
end

-- Called when the database connection fails.
function mysql:OnConnectionFailed(errorText)
    ErrorNoHalt(string.format("[mysql] Unable to connect to the database!\n%s\n", errorText))

    hook.Run("DatabaseConnectionFailed", errorText)
end

-- A function to check whether or not the module is connected to a database.
function mysql:IsConnected()
    if (self.module == "sqlite") then return true end

    return self.module == "mysqloo" and self.connection != nil and self.bConnected == true
end

marauth.mysql = mysql
