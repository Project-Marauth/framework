--- History and the overview for the Logs page: one page of records for a filter, read newest first behind a cursor, and the last day's totals by category and by half hour. Every value a filter carries reaches SQL as a bound parameter; only column names and the table name are ever written into the statement.
---@realm server

local logs = marauth.admin.logs

local COLUMNS = "id, loggedAt, type, category, actorID, actorName, targetID, targetName, summary, data"
local STATS_CACHE_SECONDS = 10

--- A LIKE pattern that matches typed text literally anywhere in a column, with `!` escaping the wildcards.
---@realm server
---@param text string
---@return string pattern
local function likePattern(text)
    return "%" .. string.gsub(text, "[!%%_]", "!%0") .. "%"
end

--- Collects WHERE clauses and their parameters in order.
---@realm server
---@return table builder
local function newWhere()
    local builder = { clauses = {}, parameters = {} }

    function builder:Add(clause, ...)
        self.clauses[#self.clauses + 1] = clause

        for _, value in ipairs({...}) do
            self.parameters[#self.parameters + 1] = value
        end
    end

    function builder:Build()
        if ( #self.clauses == 0 ) then return "", self.parameters end

        return " WHERE " .. table.concat(self.clauses, " AND "), self.parameters
    end

    return builder
end

--- Writes a filter, and optionally a cursor, as a WHERE clause. Answers the same question `marauth.admin.logs:Matches` answers for one live record.
---@realm server
---@param filter table A normalized filter.
---@param now number
---@param cursor? table `{ time, id }` of the oldest record already shown.
---@return string where
---@return table parameters
function logs:BuildWhere(filter, now, cursor)
    local where = newWhere()

    if ( filter.categories ) then
        local ids = table.GetKeys(filter.categories)
        table.sort(ids)

        local marks = {}
        for i = 1, #ids do
            marks[i] = "?"
        end

        where:Add("category IN (" .. table.concat(marks, ", ") .. ")", unpack(ids))
    end

    if ( filter.type ) then
        where:Add("type = ?", filter.type)
    end

    if ( filter.person ) then
        where:Add("(actorID = ? OR targetID = ?)", filter.person, filter.person)
    end

    local from, to = self:GetWindow(filter, now)

    if ( from ) then
        where:Add("loggedAt >= ?", from)
    end

    if ( to ) then
        where:Add("loggedAt <= ?", to)
    end

    if ( filter.player ) then
        local account = self:ReadAccount(filter.player)

        if ( account ) then
            where:Add("(actorID = ? OR targetID = ?)", account, account)
        else
            local pattern = likePattern(filter.player)
            where:Add("(actorName LIKE ? ESCAPE '!' OR targetName LIKE ? ESCAPE '!' OR summary LIKE ? ESCAPE '!')", pattern, pattern, pattern)
        end
    end

    if ( filter.q ) then
        local pattern = likePattern(filter.q)
        where:Add("(summary LIKE ? ESCAPE '!' OR actorName LIKE ? ESCAPE '!' OR targetName LIKE ? ESCAPE '!' OR type LIKE ? ESCAPE '!' OR actorID = ? OR targetID = ?)", pattern, pattern, pattern, pattern, filter.q, filter.q)
    end

    if ( cursor ) then
        where:Add("loggedAt <= ? AND (loggedAt < ? OR id < ?)", cursor.time, cursor.time, cursor.id)
    end

    return where:Build()
end

--- Turns a stored row into a record as it goes on the wire. SQLite hands numbers back as text, so every number is read again.
---@realm server
---@param row table
---@return table entry
function logs:RowToEntry(row)
    local data = isstring(row.data) and util.JSONToTable(row.data) or nil

    return {
        id = tonumber(row.id) or 0,
        time = tonumber(row.loggedAt) or 0,
        type = tostring(row.type or ""),
        category = tostring(row.category or ""),
        actorID = tostring(row.actorID or ""),
        actorName = tostring(row.actorName or ""),
        targetID = tostring(row.targetID or ""),
        targetName = tostring(row.targetName or ""),
        summary = tostring(row.summary or ""),
        data = istable(data) and data or {},
    }
end

--- Reads one page of history, newest first. Asks for one record more than a page so it can say whether anything older is left.
---@realm server
---@param filter table A normalized filter.
---@param cursor? table `{ time, id }` to read older than.
---@param callback fun(entries: table|nil, bMore: boolean) Entries are nil when the query failed.
function logs:QueryPage(filter, cursor, callback)
    if ( !self.bReady ) then
        callback(nil, false)
        return
    end

    local where, parameters = self:BuildWhere(filter, os.time(), cursor)
    local query = "SELECT " .. COLUMNS .. " FROM " .. marauth.database:Table("logs") .. where .. " ORDER BY loggedAt DESC, id DESC LIMIT " .. ( MARAUTH_LOGS_PAGE_SIZE + 1 )

    marauth.mysql:RawQuery(query, function(result, status)
        if ( status == false ) then
            callback(nil, false)
            return
        end

        local entries = {}
        local rows = istable(result) and result or {}

        for i = 1, math.min(#rows, MARAUTH_LOGS_PAGE_SIZE) do
            entries[i] = logs:RowToEntry(rows[i])
        end

        callback(entries, #rows > MARAUTH_LOGS_PAGE_SIZE)
    end, nil, parameters)
end

--- The window the activity bars cover: half-hour bars ending with the one now running.
---@realm server
---@param now number
---@return number first Start of the earliest bar.
function logs:GetBinStart(now)
    local current = now - now % MARAUTH_LOGS_BIN_SECONDS

    return current - ( MARAUTH_LOGS_BIN_COUNT - 1 ) * MARAUTH_LOGS_BIN_SECONDS
end

--- Counts the last day's records by category and by half hour, for everyone or for one person. Totals for everyone are kept for a few seconds, because every open Logs page asks on opening.
---@realm server
---@param person? string SteamID64 to count one person's records.
---@param callback fun(stats: table)
function logs:QueryStats(person, callback)
    local now = os.time()
    local first = self:GetBinStart(now)
    local stats = {
        now = now,
        first = first,
        bin = MARAUTH_LOGS_BIN_SECONDS,
        bins = {},
        categories = {},
        total = 0,
        person = person,
    }

    for i = 1, MARAUTH_LOGS_BIN_COUNT do
        stats.bins[i] = 0
    end

    if ( !self.bReady ) then
        callback(stats)
        return
    end

    if ( !person and self.statsCache and self.statsCache.first == first and SysTime() - self.statsCacheTime < STATS_CACHE_SECONDS ) then
        local cached = table.Copy(self.statsCache)
        cached.now = now
        callback(cached)
        return
    end

    local tableName = marauth.database:Table("logs")
    local scope = ""
    local parameters = { first }

    if ( person ) then
        scope = " AND (actorID = ? OR targetID = ?)"
        parameters[2] = person
        parameters[3] = person
    end

    marauth.mysql:RawQuery("SELECT category, COUNT(*) AS total FROM " .. tableName .. " WHERE loggedAt >= ?" .. scope .. " GROUP BY category", function(result, status)
        if ( status != false and istable(result) ) then
            for i = 1, #result do
                local count = tonumber(result[i].total) or 0
                stats.categories[tostring(result[i].category)] = count
                stats.total = stats.total + count
            end
        end

        marauth.mysql:RawQuery("SELECT loggedAt - (loggedAt % " .. MARAUTH_LOGS_BIN_SECONDS .. ") AS bin, COUNT(*) AS total FROM " .. tableName .. " WHERE loggedAt >= ?" .. scope .. " GROUP BY bin", function(binResult, binStatus)
            if ( binStatus != false and istable(binResult) ) then
                for i = 1, #binResult do
                    local index = math.floor(( ( tonumber(binResult[i].bin) or 0 ) - first ) / MARAUTH_LOGS_BIN_SECONDS) + 1

                    if ( index >= 1 and index <= MARAUTH_LOGS_BIN_COUNT ) then
                        stats.bins[index] = tonumber(binResult[i].total) or 0
                    end
                end
            end

            if ( !person ) then
                logs.statsCache = table.Copy(stats)
                logs.statsCacheTime = SysTime()
            end

            callback(stats)
        end, nil, parameters)
    end, nil, parameters)
end
