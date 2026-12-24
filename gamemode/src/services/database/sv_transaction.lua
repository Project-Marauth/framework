--- Serializes ordinary queries and atomic batches on the framework database connection.
---@class marauth.database
marauth.database = marauth.database or {}
marauth.database.pendingQueries = marauth.database.pendingQueries or {}
marauth.database.deferred = marauth.database.deferred or {}

local DATABASE = marauth.database
local MAX_BATCH_STATEMENTS = 32768
local SQLITE_BATCH_SLICE = 32

--- Completes an operation and releases the connection after its callback.
---@param operation table Pending database operation.
---@param result any Query results or failure detail.
---@param bSuccess boolean Whether persistence succeeded.
---@param lastID? number Last inserted row id.
function DATABASE:FinishOperation(operation, result, bSuccess, lastID)
    if ( isfunction(operation.callback) ) then
        local ok, reason = pcall(operation.callback, result, bSuccess, lastID)
        if ( !ok ) then marauth.util:PrintError("Database callback failed: " .. tostring(reason)) end
    end

    self.bQueryBusy = false
    timer.Simple(0, function() DATABASE:DrainOperations() end)
end

--- True when the driver orders queries itself. mysqloo runs every query of a connection on one worker thread in the order they were started, and runs a transaction there as one unit, so queries are handed over as soon as they are issued instead of one per tick.
---@return boolean
function DATABASE:IsPipelined()
    return marauth.mysql.module == "mysqloo"
end

--- Runs the next operation without allowing another query inside a transaction. Holds everything until `marauth.database:Initialize` has chosen the driver, so a query issued early cannot land in SQLite on a server configured for MySQL.
function DATABASE:DrainOperations()
    if ( !self.bModuleChosen and !self.connected ) then return end

    if ( self:IsPipelined() ) then
        self:DispatchPipelined()
        return
    end

    if ( self.bQueryBusy or #self.pendingQueries == 0 ) then return end

    local operation = table.remove(self.pendingQueries, 1)
    self.bQueryBusy = true

    if ( operation.statements ) then
        self:RunBatch(operation)
        return
    end

    self.originalRawQuery(marauth.mysql, operation.sql, function(result, status, lastID)
        DATABASE:FinishOperation(operation, result, status != false, lastID)
    end, operation.flags, operation.parameters or {})
end

--- Runs an operation's callback on the pipelined path, where no connection lock is held between operations.
---@param operation table Pending database operation.
---@param result any Query results or failure detail.
---@param bSuccess boolean Whether persistence succeeded.
---@param lastID? number Last inserted row id.
function DATABASE:CompleteOperation(operation, result, bSuccess, lastID)
    if ( !isfunction(operation.callback) ) then return end

    local ok, reason = pcall(operation.callback, result, bSuccess, lastID)
    if ( !ok ) then marauth.util:PrintError("Database callback failed: " .. tostring(reason)) end
end

--- Hands every waiting operation to mysqloo in issue order. Holds them while the connection is not up yet, because the driver cannot escape a parameter before it has connected; `marauth.database:OnConnected` drains them. While the map is ending each hand-off is waited on, since no callback would run afterwards.
function DATABASE:DispatchPipelined()
    if ( !marauth.mysql:IsConnected() ) then return end

    local pending = self.pendingQueries
    self.pendingQueries = {}

    for i = 1, #pending do
        local operation = pending[i]

        if ( operation.statements ) then
            self:RunTransaction(operation)
        else
            self.lastQuery = self.originalRawQuery(marauth.mysql, operation.sql, function(result, status, lastID)
                DATABASE:CompleteOperation(operation, result, status != false, lastID)
            end, operation.flags, operation.parameters or {}) or self.lastQuery
        end
    end

    if ( self.bFinishing ) then self:WaitForPipeline() end
end

--- Blocks until mysqloo has run everything handed to it. The worker runs queries in order, so the last one finishing means every earlier one has. mysqloo refuses to wait on a query that is no longer running and answers "Query not started", which here only means the work is already done.
function DATABASE:WaitForPipeline()
    local query = self.lastQuery
    if ( !query ) then return end

    if ( isfunction(query.isRunning) and !query:isRunning() ) then
        self.lastQuery = nil
        return
    end

    local ok, reason = pcall(query.wait, query)
    self.lastQuery = nil

    if ( ok or string.find(tostring(reason), "Query not started", 1, true) ) then return end

    marauth.util:PrintError("Database writes could not be confirmed before shutdown: " .. tostring(reason))
end

--- Runs a batch as one mysqloo transaction, which commits every statement or rolls all of them back. Fires `OnDatabaseBatchFailed()` after a rollback, matching the SQLite path.
---@param operation table Statements and completion callback.
function DATABASE:RunTransaction(operation)
    local statements = operation.statements

    if ( #statements == 0 ) then
        self:CompleteOperation(operation, {}, true)
        return
    end

    local transaction = marauth.mysql.connection:createTransaction()
    local queries = {}

    for i = 1, #statements do
        local query, reason = marauth.mysql:BuildQuery(statements[i].sql, statements[i].parameters)

        if ( !query ) then
            marauth.util:PrintError("Database batch could not be prepared: " .. tostring(reason))
            self:CompleteOperation(operation, reason, false)
            hook.Run("OnDatabaseBatchFailed")
            return
        end

        queries[i] = query
        transaction:addQuery(query)
    end

    transaction.onSuccess = function(_, data)
        local results = {}

        for i = 1, #queries do
            results[i] = { result = data[i], lastID = tonumber(queries[i]:lastInsert()) }
        end

        DATABASE:CompleteOperation(operation, results, true)
    end

    transaction.onError = function(_, reason)
        marauth.util:PrintError("Database batch failed and was rolled back: " .. tostring(reason))
        DATABASE:CompleteOperation(operation, reason, false)
        hook.Run("OnDatabaseBatchFailed")
    end

    transaction:start()
    self.lastQuery = transaction
end

--- Executes a batch with rollback on the first failed statement, firing `OnDatabaseBatchFailed()` once it has rolled back. The failure text is left off the hook, because it can quote the data being written.
---@param operation table Statements and completion callback.
function DATABASE:RunBatch(operation)
    local results = {}
    local index = 0

    local function fail(reason)
        DATABASE.originalRawQuery(marauth.mysql, "ROLLBACK", function()
            DATABASE:FinishOperation(operation, reason, false)
            hook.Run("OnDatabaseBatchFailed")
        end)
    end

    local function advance()
        index = index + 1
        local statement = operation.statements[index]
        if ( !statement ) then
            DATABASE.originalRawQuery(marauth.mysql, "COMMIT", function(result, status)
                if ( status == false ) then fail(result) return end

                DATABASE:FinishOperation(operation, results, true)
            end)

            return
        end

        DATABASE.originalRawQuery(marauth.mysql, statement.sql, function(result, status, lastID)
            if ( status == false ) then fail(result) return end

            results[index] = { result = result, lastID = lastID }

            if ( marauth.mysql.module != "sqlite" or index % SQLITE_BATCH_SLICE != 0 or DATABASE.bFinishing ) then
                advance()
                return
            end

            DATABASE.resumeBatch = advance
            timer.Simple(0, function()
                if ( DATABASE.resumeBatch != advance ) then return end

                DATABASE.resumeBatch = nil
                advance()
            end)
        end, nil, statement.parameters or {})
    end

    local beginSQL = marauth.mysql.module == "sqlite" and "BEGIN IMMEDIATE" or "START TRANSACTION"
    self.originalRawQuery(marauth.mysql, beginSQL, function(result, status)
        if ( status == false ) then DATABASE:FinishOperation(operation, result, false) return end

        advance()
    end)
end

--- Queues an atomic SQL batch; its callback receives results, success, and optional insert id.
---@param statements table Array of {sql, parameters?} statements.
---@param callback function Completion callback.
function DATABASE:Batch(statements, callback)
    if ( !istable(statements) or #statements > MAX_BATCH_STATEMENTS ) then
        if ( isfunction(callback) ) then callback("INVALID_BATCH", false) end
        return
    end

    for i = 1, #statements do
        if ( !istable(statements[i]) or !isstring(statements[i].sql) ) then
            if ( isfunction(callback) ) then callback("INVALID_STATEMENT", false) end
            return
        end
    end

    self:FlushDeferred()
    self.pendingQueries[#self.pendingQueries + 1] = { statements = statements, callback = callback }
    self:DrainOperations()
end

--- Buffers a write nothing waits on, so every write made in one tick commits as a single transaction. Outside a transaction each statement is its own commit, which makes SQLite create and delete a journal file, and a stack of items moving row by row pays that once per write. Any other query flushes the buffer first, so statements still reach the database in the order they were issued.
---@param sqlText string Statement with `?` placeholders.
---@param parameters? table Values for the placeholders.
function DATABASE:Defer(sqlText, parameters)
    if ( self.bFinishing ) then
        marauth.mysql:RawQuery(sqlText, nil, nil, parameters)
        return
    end

    self.deferred[#self.deferred + 1] = { sql = sqlText, parameters = parameters }
    if ( self.deferred[2] ) then return end

    timer.Simple(0, function() DATABASE:FlushDeferred() end)
end

--- Commits the buffered writes. A failed transaction replays them one at a time, so one bad write cannot cost every other write made in that tick.
function DATABASE:FlushDeferred()
    local statements = self.deferred
    if ( !statements[1] ) then return end

    self.deferred = {}

    self:Batch(statements, function(_, bSuccess)
        if ( bSuccess ) then return end

        for i = 1, #statements do
            marauth.mysql:RawQuery(statements[i].sql, nil, nil, statements[i].parameters)
        end
    end)
end

--- Runs everything still waiting, because no timer fires once the map is ending: the open batch stops yielding, the queue drains on the spot, and later writes skip the buffer.
function DATABASE:FinishPending()
    self.bFinishing = true
    self:FlushDeferred()

    if ( self:IsPipelined() ) then
        self:DispatchPipelined()
        self:WaitForPipeline()
        return
    end

    local resume = self.resumeBatch
    self.resumeBatch = nil
    if ( resume ) then resume() end

    while ( self.pendingQueries[1] and !self.bQueryBusy ) do
        self:DrainOperations()
    end
end

--- Installs the connection scheduler without modifying the bundled SQL driver. Runs again on a Lua refresh, so the wrapper never outlives the code it was built from.
function DATABASE:InstallScheduler()
    self.originalRawQuery = self.originalRawQuery or marauth.mysql.RawQuery

    function marauth.mysql:RawQuery(sqlText, callback, flags, ...)
        local parameters = {...}
        if ( istable(parameters[1]) ) then parameters = parameters[1] end
        DATABASE:FlushDeferred()
        DATABASE.pendingQueries[#DATABASE.pendingQueries + 1] = {
            sql = sqlText,
            callback = callback,
            flags = flags,
            parameters = table.Copy(parameters),
        }
        DATABASE:DrainOperations()
    end

    function marauth.mysql:Queue(sqlText, callback, parameters)
        self:RawQuery(sqlText, callback, nil, parameters or {})
    end
end

DATABASE:InstallScheduler()

hook.Add("ShutDown", "marauth.database.finishPending", function()
    DATABASE:FinishPending()
end)
