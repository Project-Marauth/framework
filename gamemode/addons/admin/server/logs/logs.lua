--- Server half of the logs: the table records are kept in, the buffer that writes them once a second in one transaction, retention, and the helpers the capture files build records with. Nothing here can hold up or change the action being logged: listeners run protected and discard what they return, a record is only ever queued in the moment, and the live feed hears about it once the database has given it an id.
---@realm server

local logs = marauth.admin.logs

-- One row per record. `summary` is the sentence the record reads as, written once so a search can match it; `data` is the payload it was built from, as JSON. Registered at addon load, which `GM:Initialize` runs before `marauth.database:Initialize`, so `SetupTables` picks it up on the same boot. The indexes the table builder cannot express are added in `EnsureIndexes`.
marauth.database.tables.logs = marauth.database.tables.logs or {
    key = "logs",
    primaryKey = "id",
    columns = {
        {"id",         "INT NOT NULL AUTO_INCREMENT"},
        {"loggedAt",   "INTEGER UNSIGNED NOT NULL DEFAULT 0"},
        {"type",       "VARCHAR(48) NOT NULL DEFAULT ''"},
        {"category",   "VARCHAR(16) NOT NULL DEFAULT ''"},
        {"actorID",    "VARCHAR(20) NOT NULL DEFAULT ''"},
        {"actorName",  "VARCHAR(96) NOT NULL DEFAULT ''"},
        {"targetID",   "VARCHAR(20) NOT NULL DEFAULT ''"},
        {"targetName", "VARCHAR(96) NOT NULL DEFAULT ''"},
        {"summary",    "VARCHAR(512) NOT NULL DEFAULT ''"},
        {"data",       "TEXT"},
    },
}

-- Records waiting for their transaction, oldest first. Kept across a Lua refresh so nothing queued is lost to an autorefresh.
logs.buffer = logs.buffer or {}
logs.bReady = logs.bReady or false
logs.localID = logs.localID or 0

logs.throttled = logs.throttled or {}
logs.throttledCount = logs.throttledCount or 0
logs.coalesced = logs.coalesced or {}
logs.coalescedCount = logs.coalescedCount or 0

local FLUSH_TIMER = "marauth.admin.logs.flush"
local COALESCE_TIMER = "marauth.admin.logs.coalesce"
local PRUNE_TIMER = "marauth.admin.logs.prune"
local FLUSH_INTERVAL = 1
local FLUSH_BATCH = 200
local BUFFER_LIMIT = 5000
local COALESCE_BATCH = 50
local MAX_THROTTLE_KEYS = 4096
local MAX_COALESCED_KEYS = 1024
local NAME_LIMIT = 96
local SUMMARY_LIMIT = 512
local DATA_LIMIT = 1500
local FIELD_LIMIT = 160
local TEXT_LIMIT = 240
local PRUNE_INTERVAL = 3600
local PRUNE_CHUNK = 5000

--- Cuts text to a length in bytes without leaving half a character at the end.
---@realm server
---@param text any
---@param limit number
---@return string text
local function clip(text, limit)
    text = tostring(text or "")
    if ( #text <= limit ) then return text end

    text = string.sub(text, 1, limit)

    while ( #text > 0 and !utf8.len(text) ) do
        text = string.sub(text, 1, #text - 1)
    end

    return text
end

--- A SteamID64 column value, or empty for anything that is not one.
---@realm server
---@param value any
---@return string steamID64
local function account(value)
    return marauth.util:IsSteamID64(value) and value or ""
end

--- Keeps a payload small enough to store and send. One that encodes too large keeps only its plain fields, with long text cut, so a record never loses its sentence to a list it happened to carry.
---@realm server
---@param payload table
---@return table data
---@return string json
local function boundPayload(payload)
    local json = util.TableToJSON(payload) or "{}"
    if ( #json <= DATA_LIMIT ) then return payload, json end

    local slim = {}

    for key, value in pairs(payload) do
        if ( isstring(value) ) then
            slim[key] = clip(value, FIELD_LIMIT)
        elseif ( isnumber(value) or isbool(value) ) then
            slim[key] = value
        end
    end

    slim.bTrimmed = true
    json = util.TableToJSON(slim) or "{}"

    if ( #json > DATA_LIMIT ) then
        slim = { bTrimmed = true }
        json = "{\"bTrimmed\":true}"
    end

    return slim, json
end

--- Copies a payload with every phrase reference in its top-level text resolved to English, so records stay in one language whatever the capture site passed (an `@key` item or need name, a packed reply).
---@realm server
---@param payload table
---@return table english
local function englishPayload(payload)
    local english = {}
    for key, value in pairs(payload) do
        english[key] = isstring(value) and marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, value) or value
    end

    return english
end

--- Records something that happened. The payload carries the fields the type's sentence is built from; the person who acted goes under `steamId`, `name` (their Steam name) and `charName`, and anyone else involved under `targetSteamId` and `targetName`, which also files the record on that person's history. Safe to call from anywhere: the record is queued and written within a second.
---@realm server
---@param id string A registered log type id.
---@param payload? table
---@return table|nil entry The queued record.
function logs:Add(id, payload)
    if ( !isstring(id) or id == "" ) then return nil end

    payload = englishPayload(istable(payload) and payload or {})

    local def = self:GetType(id)
    local data, json = boundPayload(payload)

    local entry = {
        time = os.time(),
        type = id,
        category = def.category,
        actorID = account(payload.steamId),
        actorName = clip(payload.name, NAME_LIMIT),
        targetID = account(payload.targetSteamId),
        targetName = clip(payload.targetName, NAME_LIMIT),
        summary = clip(self:Summarise(id, payload), SUMMARY_LIMIT),
        data = data,
        json = json,
    }

    if ( #self.buffer >= BUFFER_LIMIT ) then
        table.remove(self.buffer, 1)
    end

    self.buffer[#self.buffer + 1] = entry

    return entry
end

--- A stand-in id for a record the database could not take, negative so it can never collide with a stored one. The live feed still shows the record; history will not have it.
---@realm server
---@return number id
function logs:NextLocalID()
    self.localID = self.localID - 1

    return self.localID
end

--- The insert statement for one record.
---@realm server
---@param entry table
---@return table statement `{ sql, parameters }` for `marauth.database:Batch`.
function logs:BuildInsert(entry)
    return {
        sql = "INSERT INTO " .. marauth.database:Table("logs") .. " (loggedAt, type, category, actorID, actorName, targetID, targetName, summary, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
        parameters = {
            entry.time,
            entry.type,
            entry.category,
            entry.actorID,
            entry.actorName,
            entry.targetID,
            entry.targetName,
            entry.summary,
            entry.json,
        },
    }
end

--- Writes the oldest waiting records in one transaction, then hands them, ids and all, to the live feed. One batch is in flight at a time; the next follows as soon as it lands.
---@realm server
---@param bAll? boolean Write everything waiting in one batch, for shutdown.
function logs:Flush(bAll)
    if ( !self.bReady or #self.buffer == 0 ) then return end
    if ( self.bFlushing and !bAll ) then return end

    local count = bAll and #self.buffer or math.min(#self.buffer, FLUSH_BATCH)
    local rows = {}
    local statements = {}

    for i = 1, count do
        local entry = table.remove(self.buffer, 1)
        rows[i] = entry
        statements[i] = self:BuildInsert(entry)
    end

    self.bFlushing = true

    marauth.database:Batch(statements, function(results, bSuccess)
        logs:OnFlushed(rows, results, bSuccess)
    end)
end

--- Gives each written record its id and passes the batch to the live feed.
---@realm server
---@param rows table
---@param results table|string
---@param bSuccess boolean
function logs:OnFlushed(rows, results, bSuccess)
    self.bFlushing = false

    for i = 1, #rows do
        local result = bSuccess and istable(results) and results[i]
        rows[i].id = istable(result) and tonumber(result.lastID) or self:NextLocalID()
        rows[i].json = nil
    end

    if ( !bSuccess ) then
        marauth.util:PrintWarning("[logs] " .. #rows .. " records could not be written; they were shown live but are not in history.")
    end

    self:Dispatch(rows)

    if ( #self.buffer > 0 ) then
        timer.Simple(0, function()
            logs:Flush()
        end)
    end
end

--- Writes everything still collecting or waiting, because no timer fires once the map is ending.
---@realm server
function logs:FinishPending()
    self:FlushCoalesced(true)
    self:Flush(true)

    marauth.database:FinishPending()
end

--- Issues one index creation, only when it is not already there. SQLite takes `IF NOT EXISTS`; MySQL has no such clause and answers a duplicate with an error, so it is asked first.
---@realm server
---@param name string Index name.
---@param tableName string Fully-qualified table the index sits on.
---@param columns string Column list, already parenthesised.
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

--- Adds the indexes the history and the overview read through: by time for the feed and the activity bars, by person for a person's history, and by category and type for the filters.
---@realm server
function logs:EnsureIndexes()
    local tableName = marauth.database:Table("logs")

    ensureIndex("idx_" .. tableName .. "_time", tableName, "(loggedAt)")
    ensureIndex("idx_" .. tableName .. "_actor", tableName, "(actorID, loggedAt)")
    ensureIndex("idx_" .. tableName .. "_target", tableName, "(targetID, loggedAt)")
    ensureIndex("idx_" .. tableName .. "_category", tableName, "(category, loggedAt)")
    ensureIndex("idx_" .. tableName .. "_type", tableName, "(type, loggedAt)")
end

--- Opens the table for business once the database has created it: indexes, then everything that queued while it was connecting, then retention.
---@realm server
function logs:OnDatabaseReady()
    self:EnsureIndexes()
    self.bReady = true
    self:Flush()

    timer.Simple(30, function()
        logs:Prune()
    end)
end

--- Removes records older than the retention window, then the oldest beyond the row ceiling, a chunk at a time with a pause between chunks so even the first prune of a large table never holds a frame for long.
---@realm server
function logs:Prune()
    if ( !self.bReady or self.bPruning ) then return end

    local days = tonumber(MARAUTH_CONFIG_LOGS_RETENTION_DAYS) or 0
    if ( days <= 0 ) then
        self.bPruning = true
        self:TrimToCeiling()
        return
    end

    local cutoff = os.time() - days * 86400
    local tableName = marauth.database:Table("logs")

    self.bPruning = true

    marauth.mysql:RawQuery("SELECT MIN(id) AS low FROM " .. tableName, function(lowResult, lowStatus)
        local low = lowStatus != false and istable(lowResult) and istable(lowResult[1]) and tonumber(lowResult[1].low) or nil

        marauth.mysql:RawQuery("SELECT MAX(id) AS edge FROM " .. tableName .. " WHERE loggedAt < ?", function(edgeResult, edgeStatus)
            local edge = edgeStatus != false and istable(edgeResult) and istable(edgeResult[1]) and tonumber(edgeResult[1].edge) or nil

            if ( !low or !edge ) then
                logs:TrimToCeiling()
                return
            end

            logs:PruneAged(low, edge, cutoff)
        end, nil, { cutoff })
    end)
end

--- Deletes the expired records in one id range and moves on to the next, stopping past the newest expired record. The range advances whatever was deleted, so a record left behind by a clock change can never stall the sweep.
---@realm server
---@param from number First id of this chunk.
---@param edge number Newest id of an expired record.
---@param cutoff number Records before this time are expired.
function logs:PruneAged(from, edge, cutoff)
    if ( from > edge ) then
        self:TrimToCeiling()
        return
    end

    local to = from + PRUNE_CHUNK

    marauth.mysql:RawQuery("DELETE FROM " .. marauth.database:Table("logs") .. " WHERE id >= ? AND id < ? AND loggedAt < ?", function(_, status)
        if ( status == false ) then
            logs.bPruning = false
            return
        end

        timer.Simple(0.5, function()
            logs:PruneAged(to, edge, cutoff)
        end)
    end, nil, { from, to, cutoff })
end

--- Deletes the oldest records beyond `MARAUTH_CONFIG_LOGS_MAX_ROWS`, a chunk at a time, then ends the sweep. Ids only ever grow, so the span between the lowest and highest id is the row count without counting.
---@realm server
function logs:TrimToCeiling()
    local maxRows = tonumber(MARAUTH_CONFIG_LOGS_MAX_ROWS) or 0
    if ( maxRows <= 0 ) then
        self.bPruning = false
        return
    end

    local tableName = marauth.database:Table("logs")

    marauth.mysql:RawQuery("SELECT MIN(id) AS low, MAX(id) AS high FROM " .. tableName, function(result, status)
        local row = status != false and istable(result) and result[1] or nil
        local low = istable(row) and tonumber(row.low) or nil
        local high = istable(row) and tonumber(row.high) or nil

        if ( !low or !high or high - low + 1 <= maxRows ) then
            logs.bPruning = false
            return
        end

        local bound = math.min(low + PRUNE_CHUNK, high - maxRows + 1)

        marauth.mysql:RawQuery("DELETE FROM " .. tableName .. " WHERE id < ?", function(_, deleteStatus)
            if ( deleteStatus == false ) then
                logs.bPruning = false
                return
            end

            timer.Simple(0.5, function()
                logs:TrimToCeiling()
            end)
        end, nil, { bound })
    end)
end

--- Forgets lapsed throttle windows, and everything when a flood of keys left nothing lapsed to forget.
---@realm server
---@param now number Current `SysTime`.
function logs:PruneThrottles(now)
    for key, expires in pairs(self.throttled) do
        if ( expires <= now ) then
            self.throttled[key] = nil
            self.throttledCount = self.throttledCount - 1
        end
    end

    if ( self.throttledCount >= MAX_THROTTLE_KEYS ) then
        self.throttled = {}
        self.throttledCount = 0
    end
end

--- Lets one call through per key per window, for actions where the first of a burst says everything. Use `Coalesce` when the total matters.
---@realm server
---@param key string What is being limited, usually the log type and the player.
---@param seconds number Window length.
---@return boolean bAllowed
function logs:Throttle(key, seconds)
    local now = SysTime()
    local expires = self.throttled[key]
    if ( expires and expires > now ) then return false end

    if ( !expires ) then
        self.throttledCount = self.throttledCount + 1

        if ( self.throttledCount >= MAX_THROTTLE_KEYS ) then
            self:PruneThrottles(now)
            self.throttledCount = self.throttledCount + 1
        end
    end

    self.throttled[key] = now + seconds

    return true
end

--- Records every collecting record whose window has closed, a batch at a time. Stops its timer once nothing is collecting.
---@realm server
---@param bAll? boolean Record everything now, for shutdown.
function logs:FlushCoalesced(bAll)
    local now = SysTime()
    local sent = 0

    for key, pending in pairs(self.coalesced) do
        if ( !bAll and pending.expires > now ) then continue end

        self.coalesced[key] = nil
        self.coalescedCount = self.coalescedCount - 1
        self:Add(pending.type, pending.payload)
        sent = sent + 1

        if ( !bAll and sent >= COALESCE_BATCH ) then return end
    end

    if ( self.coalescedCount <= 0 ) then
        self.coalescedCount = 0
        timer.Remove(COALESCE_TIMER)
    end
end

--- Opens or continues a record that collects activity for a window and is written once when the window closes. The caller folds its numbers into the returned payload. `open` only runs for the first of a window, so names are taken while the player is certainly still connected.
---@realm server
---@param id string Log type id.
---@param key string What separates one running total from another, usually the players involved.
---@param seconds number Window length.
---@param open fun(...): table Builds the payload.
---@param ... any Passed to `open`.
---@return table payload The record still collecting.
function logs:Coalesce(id, key, seconds, open, ...)
    local fullKey = id .. ":" .. key
    local pending = self.coalesced[fullKey]
    if ( pending ) then return pending.payload end

    if ( self.coalescedCount >= MAX_COALESCED_KEYS ) then
        self:FlushCoalesced(true)
    end

    local payload = open(...)
    self.coalesced[fullKey] = {
        type = id,
        payload = payload,
        expires = SysTime() + seconds,
    }
    self.coalescedCount = self.coalescedCount + 1

    if ( !timer.Exists(COALESCE_TIMER) ) then
        timer.Create(COALESCE_TIMER, 1, 0, function()
            logs:FlushCoalesced()
        end)
    end

    return payload
end

--- Abandons a record still collecting, for when something better has replaced it.
---@realm server
---@param id string Log type id.
---@param key string The key it was opened with.
function logs:DropCoalesced(id, key)
    local fullKey = id .. ":" .. key
    if ( !self.coalesced[fullKey] ) then return end

    self.coalesced[fullKey] = nil
    self.coalescedCount = self.coalescedCount - 1
end

--- Listens to a hook purely to log it. A listener that fails prints instead of breaking the action it watches, and nothing it returns can change that action's outcome.
---@realm server
---@param event string Hook name.
---@param name string Short listener name, unique within the logs.
---@param listener function
function logs:Listen(event, name, listener)
    local id = "marauth.admin.logs." .. name

    hook.Add(event, id, function(...)
        local bOk, message = pcall(listener, ...)
        if ( !bOk ) then
            marauth.util:PrintWarning("[logs] listener " .. id .. " failed: " .. tostring(message))
        end
    end)
end

--- Whether an entity is a connected person. Bots are left out of every log.
---@realm server
---@param client any
---@return boolean bHuman
function logs:IsHuman(client)
    return IsValid(client) and client:IsPlayer() and !client:IsBot()
end

--- Whether a character is worth logging at all. Bots have stand-in characters that skills and balances still tick on.
---@realm server
---@param character any
---@return boolean bTracked
function logs:IsTrackedCharacter(character)
    return istable(character) and !character.bBot
end

--- The identifying fields of whoever acted: their Steam name and account, and the character they had loaded. Nothing private about the character is copied.
---@realm server
---@param client Player|nil
---@param character? table Defaults to their loaded character.
---@return table payload
function logs:Snapshot(client, character)
    local bPlayer = IsValid(client) and client:IsPlayer()
    character = character or ( bPlayer and client:GetCharacter() or nil )

    return {
        name = bPlayer and client:SteamName() or "Console",
        steamId = bPlayer and client:SteamID64() or nil,
        charId = istable(character) and character:GetID() or nil,
        charName = istable(character) and character:GetName() or nil,
    }
end

--- Sets the second person on a record, which also files it on that person's history.
---@realm server
---@param payload table
---@param target Player|nil
---@return table payload
function logs:AddTarget(payload, target)
    if ( !self:IsHuman(target) ) then return payload end

    payload.targetSteamId = target:SteamID64()
    payload.targetName = target:Nick()

    return payload
end

--- Sets the item on a record without touching the row's extras.
---@realm server
---@param payload table
---@param definition table Item definition.
---@param count? number
---@return table payload
function logs:AddItem(payload, definition, count)
    payload.itemId = definition.id
    payload.itemName = definition.name or definition.id
    payload.count = count

    return payload
end

--- Names whoever did something to a character: a person by account and name, which files the record on their history too, anything else by entity class.
---@realm server
---@param payload table
---@param attacker Entity|nil
---@return table payload
function logs:AddAttacker(payload, attacker)
    if ( self:IsHuman(attacker) ) then
        payload.attackerSteamId = attacker:SteamID64()
        payload.attackerName = attacker:Nick()

        return self:AddTarget(payload, attacker)
    end

    if ( IsValid(attacker) and !attacker:IsWorld() ) then
        payload.attackerClass = attacker:GetClass()
    end

    return payload
end

--- Identifies a character's owner whether or not they are online, for hooks that hand over a character rather than a player.
---@realm server
---@param character table
---@return table payload
---@return Player|nil client The owner, when connected.
function logs:CharacterRecord(character)
    local client = character:GetPlayer()
    if ( IsValid(client) ) then
        return self:Snapshot(client, character), client
    end

    local payload = self:Snapshot(nil, character)
    payload.name = character:GetName()
    payload.steamId = character.steamID64

    return payload
end

--- Sets a character as the second party on a record, online or not.
---@realm server
---@param payload table
---@param character table
---@return table payload
function logs:AddCharacterTarget(payload, character)
    local subject = self:CharacterRecord(character)
    payload.targetSteamId = subject.steamId
    payload.targetName = subject.charName
    payload.targetCharId = subject.charId

    return payload
end

--- Resolves whoever a framework hook names as responsible, which may be a player, a bare SteamID64, or nothing at all for the console.
---@realm server
---@param staff Player|string|nil
---@param name? string Display name to use when the hook only had an id.
---@return table payload `Snapshot` of the actor.
function logs:StaffRecord(staff, name)
    local label = isstring(name) and name != "" and name or nil

    if ( isstring(staff) ) then
        if ( !marauth.util:IsSteamID64(staff) ) then
            return { name = label or "Console" }
        end

        local client = player.GetBySteamID64(staff)
        if ( !self:IsHuman(client) ) then
            return { name = label or staff, steamId = staff }
        end

        staff = client
    end

    if ( self:IsHuman(staff) ) then
        return self:Snapshot(staff)
    end

    return { name = label or "Console" }
end

--- A display name for an account, when that person happens to be online.
---@realm server
---@param steamID64 string
---@return string|nil name
function logs:OnlineName(steamID64)
    local client = isstring(steamID64) and player.GetBySteamID64(steamID64) or nil

    return IsValid(client) and client:Nick() or nil
end

--- Bounds free text and blanks anything shaped like an address, so a reason written by a person or a detector cannot carry one into the logs.
---@realm server
---@param text any
---@return string text
function logs:ScrubText(text)
    if ( !isstring(text) ) then return "" end

    return clip(string.gsub(text, "%d+%.%d+%.%d+%.%d+", "[address]"), TEXT_LIMIT)
end

hook.Add("OnDatabaseTablesReady", "marauth.admin.logs.ready", function()
    logs:OnDatabaseReady()
end)

hook.Add("ShutDown", "marauth.admin.logs.finish", function()
    logs:FinishPending()
end)

timer.Create(FLUSH_TIMER, FLUSH_INTERVAL, 0, function()
    logs:Flush()
end)

timer.Create(PRUNE_TIMER, PRUNE_INTERVAL, 0, function()
    logs:Prune()
end)
