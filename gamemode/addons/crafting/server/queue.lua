local CRAFTING = marauth.crafting
local QUEUE_LIMIT = 10
local STATION_RANGE = 160
CRAFTING.quotes = CRAFTING.quotes or {}
CRAFTING.requests = CRAFTING.requests or {}
CRAFTING.quoteSerial = CRAFTING.quoteSerial or 0
CRAFTING.quoteEpoch = CRAFTING.quoteEpoch or util.CRC(tostring(os.time()) .. ":" .. tostring(SysTime()))

--- Provisions the private table once per database prefix and releases the load barrier only after completion.
function CRAFTING:ProvisionPersistence()
    local name = marauth.database:Table("crafting")
    if ( self.bProvisioning or self.bPersistenceReady and self.persistenceTable == name ) then
        return
    end

    self.bProvisioning = true
    self.bPersistenceReady = false

    marauth.database:CreateTable(marauth.database.tables.crafting, function(bSuccess)
        CRAFTING.bProvisioning = nil
        CRAFTING.bPersistenceReady = bSuccess

        if ( bSuccess ) then
            CRAFTING.persistenceTable = name
            CRAFTING:RecoverPersistentDrops()
        end
    end)
end

--- Fingerprints facts that affect a quote without treating backpack rearrangement as a price change.
function CRAFTING:GetQuoteSignature(character)
    local values = {}
    values[#values + 1] = "multiplier:" .. tostring(MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER or 2)

    for id, entry in pairs(character.inventory.items) do
        local data = marauth.item.row:GetData(tonumber(id))
        values[#values + 1] = "item:" .. id .. ":" .. entry.class .. ":" .. tostring(data.bIssued) .. ":" .. tostring(data[MARAUTH_DATA_DURABILITY])
    end

    local skills = {}
    for id, recipe in pairs(self.recipes) do
        if ( recipe.craftingSkill ) then
            skills[recipe.craftingSkill] = true
        end

        values[#values + 1] = "recipe:" .. id .. ":" .. tostring(recipe.duration) .. ":" .. tostring(recipe.craftingSkillLevel) .. ":" .. tostring(recipe.craftingXP) .. ":" .. tostring(recipe.blueprint)

        for _, field in ipairs({"ingredients", "tools", "outputs", "returns", "returnInputs", "scalableInputs", "workbenches"}) do
            for class, count in pairs(recipe[field] or {}) do
                values[#values + 1] = id .. ":" .. field .. ":" .. class .. ":" .. tostring(count)
            end
        end
    end

    for id in pairs(skills) do
        values[#values + 1] = "skill:" .. id .. ":" .. character:GetSkillLevel(id) .. ":" .. marauth.progression.skill:GetMaxLevel(id)
    end

    for id in pairs(self.knownBlueprints[character:GetID()] or {}) do
        values[#values + 1] = "blueprint:" .. id
    end

    for _, job in ipairs((self.states[character:GetID()] or {}).jobs or {}) do
        values[#values + 1] = "job:" .. job.id .. ":" .. tostring(job.bRefund)
    end

    table.sort(values)

    return util.CRC(table.concat(values, "|"))
end

--- Accepts each owner/station quote and request identity once, rejecting stale prices or repeated delivery.
function CRAFTING:ValidateSubmission(client, station, token, requestID)
    local bAllowed, _, code = self:CanUseStation(client, station)
    if ( !bAllowed ) then
        return false, code
    end

    if ( !isstring(token) or !isstring(requestID) or #requestID < 1 or #requestID > 64 ) then
        return false, "INVALID_REQUEST"
    end

    local character = client:GetCharacter()
    local charID = character:GetID()
    local requests = self.requests[charID] or {}
    for _, id in ipairs(requests) do
        if ( id == requestID ) then
            return false, "DUPLICATE_REQUEST"
        end
    end

    local quote = self.quotes[charID]
    if ( !quote or quote.token != token or quote.station != station or quote.signature != self:GetQuoteSignature(character) ) then
        return false, "STALE_QUOTE"
    end

    requests[#requests + 1] = requestID

    if ( #requests > 64 ) then
        table.remove(requests, 1)
    end

    self.requests[charID] = requests
    self.quotes[charID] = nil

    return true
end

--- Produces the two statements used to replace one private character state atomically.
---@param charID number
---@param state table
---@return table statements
local function stateStatements(charID, state)
    local name = marauth.database:Table("crafting")
    return {
        {sql = "DELETE FROM " .. name .. " WHERE charID = ?", parameters = {charID}},
        {sql = "INSERT INTO " .. name .. " (charID, state) VALUES (?, ?)", parameters = {charID, util.TableToJSON(state)}},
    }
end

--- Counts distinct escrow tool instances for the owner's quote mirror.
---@param state table
---@return table counts
local function toolCounts(state, stationKey)
    local counts = {}
    for _, tool in ipairs(state.tools or {}) do
        if ( !stationKey or tool.stationKey == stationKey ) then
            counts[tool.class] = (counts[tool.class] or 0) + 1
        end
    end

    return counts
end

--- Publishes the committed private state without broadcasting it to other characters.
---@param charID number
---@param state table
function CRAFTING:PublishState(charID, state)
    local previous = self.knownBlueprints[charID]
    local bBlueprintsChanged = previous == nil
    for id, value in pairs(state.blueprints) do
        if ( !previous or previous[id] != value ) then bBlueprintsChanged = true end
    end

    for id, value in pairs(previous or {}) do
        if ( state.blueprints[id] != value ) then bBlueprintsChanged = true end
    end

    self.states[charID] = state
    self.knownBlueprints[charID] = state.blueprints
    self.escrowToolCounts[charID] = toolCounts(state)
    local character = marauth.character and marauth.character.stored[charID]
    local client = character and character:GetPlayer()
    if ( bBlueprintsChanged and IsValid(client) and client:GetCharacter() == character ) then
        local payload = {characterID = charID, blueprints = table.Copy(state.blueprints)}

        net.Start("marauth.crafting.blueprints")
            net.WriteTable(payload)
        net.Send(client)
    end

    self:PublishResearch(charID, state)
end

--- Exposes the private state replacement for attended progress and durable world-drop journals.
function CRAFTING:StateStatements(charID, state)
    return stateStatements(charID, state)
end

--- Marks removed unfinished recipes and legacy timers as durable original-row refund claims without requiring backpack space.
function CRAFTING:RefundMissing(character, callback)
    local charID = character:GetID()
    local current = self.states[charID]
    if ( !current or self.pending[charID] ) then
        if ( callback ) then
            callback(false)
        end

        return
    end

    local state = table.Copy(current)
    local bChanged = self:MigrateState(state)
    for _, job in ipairs(state.jobs) do
        local recipe = self:GetRecipe(job.recipeID)
        if ( !job.bRefund and !job.bComplete and (!recipe or recipe.bInvalid) ) then
            job.bRefund = true
            job.refundReason = "RECIPE_REMOVED"
            bChanged = true
        end
    end

    if ( !bChanged ) then
        if ( callback ) then
            callback(true)
        end

        return
    end

    self.pending[charID] = true

    character.inventory:Exchange({
        statements = stateStatements(charID, state),
        publish = function()
            CRAFTING:PublishState(charID, state)
        end,
    }, function(bSuccess)
        CRAFTING.pending[charID] = nil

        if ( callback ) then
            callback(bSuccess)
        end
    end)
end

--- Loads durable jobs and hydrates every same-instance escrow before allowing mutations.
---@param character table
---@param callback? function
function CRAFTING:LoadCharacter(character, callback)
    if ( !self.bPersistenceReady or !istable(character.inventory) ) then
        if ( callback ) then
            callback(false, "LOADING")
        end

        return false, "LOADING"
    end

    local charID = character:GetID()
    if ( self.states[charID] ) then
        self.knownBlueprints[charID] = nil
        self.researchMirrors[charID] = nil
        self:PublishState(charID, self.states[charID])
        self:RefundMissing(character, callback)
        return
    end

    if ( self.pending[charID] ) then
        return
    end

    self.pending[charID] = true
    local query = marauth.mysql:Select(marauth.database:Table("crafting"))
    query:Select("state")
    query:Where("charID", charID)

    query:Callback(function(result, status)
        if ( status == false ) then
            CRAFTING.pending[charID] = nil

            if ( callback ) then
                callback(false)
            end

            return
        end

        local encoded = istable(result) and result[1] and result[1].state
        local state = encoded and util.JSONToTable(encoded) or {nextID = 0, jobs = {}, tools = {}, blueprints = {}}
        if ( !istable(state) or !istable(state.jobs) or !istable(state.tools) or !istable(state.blueprints) ) then
            CRAFTING.pending[charID] = nil
            marauth.util:PrintError("Crafting state cannot be decoded for character " .. charID)

            if ( callback ) then
                callback(false)
            end

            return
        end

        local ids = {}
        local classes = {}
        for _, tool in ipairs(state.tools) do
            ids[#ids + 1] = tool.id
            classes[tool.id] = tool.class
        end

        for _, job in ipairs(state.jobs) do
            for _, input in ipairs(job.inputs) do
                ids[#ids + 1] = input.id
                classes[input.id] = input.class
            end
        end

        marauth.item.row:HydrateMany(ids, function(bSuccess)
            for _, id in ipairs(ids) do
                local row = marauth.item.row:Get(id)
                if ( !row or row.invID != 0 or row.class != classes[id] or row.data["transaction.inventory"] != character.inventory.id ) then
                    bSuccess = false
                end
            end

            CRAFTING.pending[charID] = nil

            if ( !bSuccess ) then
                if ( callback ) then
                    callback(false)
                end

                return
            end

            for _, job in ipairs(state.jobs) do
                if ( job.ownerID and job.ownerID != charID ) then bSuccess = false end
            end

            if ( !bSuccess ) then
                if ( callback ) then
                    callback(false)
                end

                return
            end

            CRAFTING:PublishState(charID, state)
            CRAFTING:RefundMissing(character, callback)
        end)
    end)

    query:Execute()
end

--- Validates a nearby registered station and the active character before station interactions.
---@param client Player
---@param station Entity
---@param stationType? string
---@return boolean allowed
---@return table|nil definition
---@return string|nil code
function CRAFTING:CanUseStation(client, station, stationType)
    if ( !marauth.util:IsValidPlayer(client) or !client:Alive() ) then
        return false, nil, "INVALID_PLAYER"
    end

    if ( !marauth.inventory:CanInteract(client) ) then
        return false, nil, "INTERACTION_BLOCKED"
    end

    if ( !istable(client:GetCharacter()) ) then
        return false, nil, "NO_CHARACTER"
    end

    if ( !istable(client:GetCharacter().inventory) ) then
        return false, nil, "LOADING"
    end

    if ( !IsValid(station) or !station.GetWorkbenchID or station.bCraftingStation != true ) then
        return false, nil, "INVALID_STATION"
    end

    local id = station:GetWorkbenchID()
    local definition = self:GetWorkbench(id)
    if ( !definition ) then
        return false, nil, "UNKNOWN_STATION"
    end

    if ( stationType and id != stationType and definition.type != stationType ) then
        return false, nil, "WRONG_STATION"
    end

    local position = client:GetShootPos()
    if ( position:DistToSqr(station:NearestPoint(position)) > STATION_RANGE * STATION_RANGE ) then
        return false, nil, "TOO_FAR"
    end

    if ( isfunction(station.CanPlayerUse) and station:CanPlayerUse(client) == false ) then
        return false, nil, "ACCESS_DENIED"
    end

    if ( isfunction(definition.CanUse) and definition:CanUse(client, station) == false ) then
        return false, nil, "ACCESS_DENIED"
    end

    return true, definition
end

--- Builds an owner-targeted snapshot from explicit completed flags and current physical bench attendance.
---@param character table
---@param station Entity
---@return table snapshot
function CRAFTING:Snapshot(character, station)
    local state = self.states[character:GetID()]
    local stationID = IsValid(station) and station:GetWorkbenchID() or ""
    local definition = self:GetWorkbench(stationID) or {}
    local snapshot = {
        characterID = character:GetID(),
        station = station,
        stationID = stationID,
        title = definition.name or "@crafting.workspace.title",
        queue = {},
        blueprints = state and table.Copy(state.blueprints) or {},
        research = state and table.Copy(state.research or {}) or {},
        escrowTools = state and toolCounts(state, IsValid(station) and self:BindingKey(self:GetStationBinding(station)) or "") or {},
        issuedRows = {},
        bReady = state != nil and self.bPersistenceReady == true,
    }

    for id in pairs(character.inventory.items) do
        if ( marauth.item.row:GetData(tonumber(id)).bIssued == true ) then
            snapshot.issuedRows[tonumber(id)] = true
        end
    end

    self.quoteSerial = self.quoteSerial + 1
    snapshot.quoteToken = self.quoteEpoch .. ":" .. character:GetID() .. ":" .. self.quoteSerial
    self.quotes[character:GetID()] = {token = snapshot.quoteToken, station = station, signature = self:GetQuoteSignature(character)}
    snapshot.queue = self:QueueSnapshot(character, station)

    return snapshot
end

--- Returns only owner queue presentation fields for compact attended-progress updates.
function CRAFTING:QueueSnapshot(character, station)
    local queue = {}
    local state = self.states[character:GetID()]
    for _, job in ipairs(state and state.jobs or {}) do
        local status, pauseReason = self:GetJobStatus(character, job)
        queue[#queue + 1] = {
            id = job.id,
            recipeID = job.recipeID,
            name = job.name,
            stationID = job.stationID,
            progress = job.progress or 0,
            duration = job.duration,
            remaining = math.max(0, job.duration - (job.progress or 0)),
            serverTime = os.time(),
            pauseReason = pauseReason,
            status = status,
            bCanCancel = !job.bRefund and !job.bComplete and self:MatchesBinding(job.stationBinding, station),
        }
    end

    return queue
end

--- Acquires the character mutation lock after validating station and durable state availability.
---@return table|nil character
---@return table|nil state
---@return string|nil code
local function acquire(client, station)
    if ( !CRAFTING.bPersistenceReady ) then
        return nil, nil, "LOADING"
    end

    local bAllowed, _, code = CRAFTING:CanUseStation(client, station)
    if ( !bAllowed ) then
        return nil, nil, code
    end

    local character = client:GetCharacter()
    local id = character:GetID()
    if ( CRAFTING.pending[id] ) then
        return nil, nil, "BUSY"
    end

    local state = CRAFTING.states[id]
    if ( !state ) then
        CRAFTING:LoadCharacter(character)
        return nil, nil, "LOADING"
    end

    CRAFTING.pending[id] = true

    return character, table.Copy(state)
end

--- Completes a queue mutation and releases its character lock.
local function finish(character, callback, bSuccess, result, code)
    CRAFTING.pending[character:GetID()] = nil

    if ( callback ) then
        callback(bSuccess, result, code)
    end

    CRAFTING:DrainDisconnect(character)
end

--- Returns one escrow snapshot from the authoritative row cache.
local function rowSnapshot(id)
    local row = marauth.item.row:Get(id)
    return {id = id, class = row.class, data = table.Copy(row.data or {})}
end

--- Selects deterministic, unbroken backpack rows without reserving them yet.
local function selectRows(inventory, requirements, selected, predicate)
    local rows = {}
    local ids = {}
    for id in pairs(inventory.items) do
        ids[#ids + 1] = tonumber(id)
    end

    table.sort(ids)

    for class, count in pairs(requirements) do
        for _, id in ipairs(ids) do
            local entry = inventory.items[id]
            if ( count > 0 and entry.class == class and !selected[id] and marauth.item.row:GetData(id).bIssued != true and !marauth.durability:IsBroken(id) and (!predicate or predicate(id)) ) then
                rows[#rows + 1] = rowSnapshot(id)
                selected[id] = true
                count = count - 1
            end
        end

        if ( count > 0 ) then
            return nil
        end
    end

    return rows
end

--- Lets a schema change how long a job takes through `ModifyCraftDuration`, server side only; the workspace estimate still shows the quoted time. Never drops below one second.
---@realm server
---@param client Player Player starting the job.
---@param station Entity Bench the job runs at.
---@param recipeID string Recipe being crafted.
---@param duration number Quoted duration in seconds.
---@return number duration Seconds the job takes.
local function resolveDuration(client, station, recipeID, duration)
    local override = hook.Run("ModifyCraftDuration", client, station, recipeID, duration)
    if ( !isnumber(override) or override != override or math.abs(override) == math.huge ) then return duration end

    return math.max(1, math.ceil(override))
end

--- Plans one instance of a batch after rounding each authored input independently.
local function queueOne(client, station, character, state, recipeID, quote, selected)
    local binding = CRAFTING:GetStationBinding(station)
    local stationKey = CRAFTING:BindingKey(binding)
    local inputs = selectRows(character.inventory, quote.ingredients, selected)
    if ( !inputs ) then
        return nil, "MISSING_MATERIALS"
    end

    local toolIDs = {}
    local neededTools = table.Copy(quote.tools)
    local costs = {}
    local bWorn = false
    local function usableTool(id)
        local definition = marauth.item.row:GetDefinition(id)
        local cost = marauth.durability:GetCost(definition, "crafting", client, id)
        local available = marauth.durability:Resolve(id, definition)
        local reserved = 0
        for _, pendingJob in ipairs(state.jobs) do
            if ( !pendingJob.bRefund ) then
                reserved = reserved + (pendingJob.toolWear[tostring(id)] or 0)
            end
        end

        if ( available and (available - reserved <= 0 or available - reserved < cost) ) then
            bWorn = true
            return false
        end

        costs[id] = cost

        return true
    end

    for _, tool in ipairs(state.tools) do
        if ( tool.stationKey == stationKey and (neededTools[tool.class] or 0) > 0 and !marauth.durability:IsBroken(tool.id) and usableTool(tool.id) ) then
            toolIDs[#toolIDs + 1] = tool.id
            neededTools[tool.class] = neededTools[tool.class] - 1
        end
    end

    local newTools = selectRows(character.inventory, neededTools, selected, usableTool)
    if ( !newTools ) then
        return nil, bWorn and "TOOL_WORN" or "MISSING_TOOLS"
    end

    for _, tool in ipairs(newTools) do
        tool.stationKey = stationKey
        tool.stationBinding = table.Copy(binding)
        state.tools[#state.tools + 1] = tool
        toolIDs[#toolIDs + 1] = tool.id
    end

    local toolWear = {}
    for _, id in ipairs(toolIDs) do
        toolWear[tostring(id)] = costs[id] or 0
    end

    local recipe = CRAFTING:GetRecipe(recipeID)
    state.nextID = (tonumber(state.nextID) or 0) + 1
    local job = {
        version = 2,
        ownerID = character:GetID(),
        id = state.nextID,
        recipeID = recipeID,
        name = recipe.name,
        stationID = station:GetWorkbenchID(),
        compatibleStations = table.Copy(recipe.workbenches),
        stationBinding = binding,
        progress = 0,
        bComplete = false,
        duration = resolveDuration(client, station, recipeID, math.ceil(quote.duration)),
        inputs = inputs,
        tools = toolIDs,
        toolWear = toolWear,
        outputs = quote.outputs,
        returns = quote.returns,
        craftingSkill = recipe.craftingSkill,
        craftingSkillLevel = recipe.craftingSkillLevel,
        craftingXP = recipe.craftingXP,
    }
    state.jobs[#state.jobs + 1] = job
    local detached = {}
    for _, row in ipairs(inputs) do
        detached[#detached + 1] = row.id
    end

    for _, row in ipairs(newTools) do
        detached[#detached + 1] = row.id
    end

    return detached
end

--- Reserves an entire bounded batch and persists its FIFO jobs in one inventory transaction. Fires `CanPlayerStartCraft(client, station, recipeID, count)` before quoting, return false (and a reason) to refuse; `ModifyCraftDuration(client, station, recipeID, duration)` may return a new time in seconds for each job.
---@param client Player
---@param station Entity
---@param recipeID string
---@param callback? function
---@param count? number
function CRAFTING:Submit(client, station, recipeID, callback, count)
    count = count or 1
    if ( !isnumber(count) or count < 1 or count > QUEUE_LIMIT or count != math.floor(count) ) then
        if ( callback ) then
            callback(false, nil, "BAD_AMOUNT")
        end

        return
    end

    local character, state, code = acquire(client, station)
    if ( !character ) then
        if ( callback ) then
            callback(false, nil, code)
        end

        return
    end

    if ( #state.jobs + count > QUEUE_LIMIT ) then
        finish(character, callback, false, nil, "QUEUE_FULL")
        return
    end

    local bStartAllowed, startReason = hook.Run("CanPlayerStartCraft", client, station, recipeID, count)
    if ( bStartAllowed == false ) then
        finish(character, callback, false, nil, isstring(startReason) and startReason or "NOT_ALLOWED")
        return
    end

    local bAllowed, quote, reason = self:Quote(character, recipeID, station:GetWorkbenchID(), self:BindingKey(self:GetStationBinding(station)))
    if ( !bAllowed ) then
        finish(character, callback, false, nil, reason)
        return
    end

    local selected = {}
    local detached = {}
    for _ = 1, count do
        local ids, failure = queueOne(client, station, character, state, recipeID, quote, selected)
        if ( !ids ) then
            finish(character, callback, false, nil, failure)
            return
        end

        for _, id in ipairs(ids) do
            detached[#detached + 1] = id
        end
    end

    if ( #detached > 1024 ) then
        finish(character, callback, false, nil, "BATCH_TOO_LARGE")
        return
    end

    character.inventory:Exchange({
        detach = detached,
        statements = stateStatements(character:GetID(), state),
        publish = function()
            CRAFTING:PublishState(character:GetID(), state)
        end,
    }, function(bSuccess, result, failure)
        finish(character, callback, bSuccess, result, failure)
    end)
end

--- Separates released tool instances from those still referenced by any remaining job.
local function releaseTools(state)
    local referenced = {}
    for _, job in ipairs(state.jobs) do
        for _, id in ipairs(job.tools) do
            referenced[id] = true
        end
    end

    local restore = {}
    local retained = {}
    for _, tool in ipairs(state.tools) do
        if ( referenced[tool.id] ) then
            retained[#retained + 1] = tool
        else
            restore[#restore + 1] = rowSnapshot(tool.id)
        end
    end

    state.tools = retained

    return restore
end

--- Cancels queued or partially attended work into original-row returns or a persistent refund when the backpack is full.
function CRAFTING:Cancel(client, station, jobID, callback)
    local character, state, code = acquire(client, station)
    if ( !character ) then
        if ( callback ) then
            callback(false, nil, code)
        end

        return
    end

    local targetIndex

    for index, job in ipairs(state.jobs) do
        if ( job.id == tonumber(jobID) ) then
            targetIndex = index
        end
    end

    if ( !targetIndex ) then
        finish(character, callback, false, nil, "UNKNOWN_JOB")
        return
    end

    local job = state.jobs[targetIndex]
    if ( job.bRefund ) then
        finish(character, callback, false, nil, "ALREADY_CANCELLED")
        return
    end

    if ( job.bComplete ) then
        finish(character, callback, false, nil, "ALREADY_COMPLETE")
        return
    end

    if ( !self:MatchesBinding(job.stationBinding, station) ) then
        finish(character, callback, false, nil, "WRONG_STATION")
        return
    end

    job.bRefund = true
    local refundState = table.Copy(state)
    table.remove(state.jobs, targetIndex)
    local restore = releaseTools(state)
    for _, input in ipairs(job.inputs) do restore[#restore + 1] = input end

    local function persistRefund()
        character.inventory:Exchange({
            statements = stateStatements(character:GetID(), refundState),
            publish = function() CRAFTING:PublishState(character:GetID(), refundState) end,
        }, function(bSuccess, result, failure)
            finish(character, callback, bSuccess, result, failure)
        end)
    end

    character.inventory:Exchange({
        restore = restore,
        statements = stateStatements(character:GetID(), state),
        publish = function()
            CRAFTING:PublishState(character:GetID(), state)
        end,
    }, function(bSuccess, result, failure)
        if ( !bSuccess and failure == "NO_SPACE" ) then persistRefund() return end

        finish(character, callback, bSuccess, result, failure)
    end)
end

--- Returns the row data every item a claim makes is stamped with under `MARAUTH_DATA_CRAFTED`: when it was claimed and the zone the bench stands in, so later systems can tell fresh assembly from old stock and trace where it was made.
---@realm server
---@param station Entity Crafting station the claim is made at.
---@return table data Row data for one crafted output.
function CRAFTING:GetAssemblyData(station)
    local zone = marauth.zone and IsValid(station) and marauth.zone:GetAtPosition(station:GetPos()) or nil

    return {
        [MARAUTH_DATA_CRAFTED] = {
            time = os.time(),
            zone = istable(zone) and zone.id or nil,
        },
    }
end

--- Resolves what a finished job hands out, letting a schema change it through `ModifyCraftOutputs`; only registered item classes with whole counts survive the change, and a change that leaves nothing valid is ignored.
---@realm server
---@param client Player Player claiming the job.
---@param station Entity Bench the job was run at.
---@param job table Finished job.
---@return table outputs Item class -> count.
local function resolveOutputs(client, station, job)
    local outputs = job.outputs or {}
    local override = hook.Run("ModifyCraftOutputs", client, station, job, table.Copy(outputs))
    if ( !istable(override) ) then return outputs end

    local valid = {}
    for class, count in pairs(override) do
        if ( isstring(class) and marauth.item:Get(class) and isnumber(count) and count >= 1 and count == math.floor(count) and count <= 2147483647 ) then
            valid[class] = count
        end
    end

    if ( next(valid) == nil ) then return outputs end

    return valid
end

--- Claims compatible finished jobs and awards their aggregate XP exactly once in the same transaction; made outputs carry the assembly stamp from `GetAssemblyData`, returned tools do not. Fires `ModifyCraftOutputs(client, station, job, outputs)` per finished job, which may return a replacement `{ [class] = count }` table; `OnCraftingClaimed` runs after the claim commits.
function CRAFTING:Claim(client, station, callback)
    local character, state, code = acquire(client, station)
    if ( !character ) then
        if ( callback ) then
            callback(false, nil, code)
        end

        return
    end

    local completed = {}
    local retained = {}
    local destroy = {}
    local give = {}
    local wear = {}
    local refunded = {}
    local claimCount = 0
    local assembly = self:GetAssemblyData(station)
    for _, job in ipairs(state.jobs) do
        local recipe = self:GetRecipe(job.recipeID)
        if ( (!recipe or recipe.bInvalid) and !job.bComplete ) then
            job.bRefund = true
        end

        if ( (job.bRefund or job.bComplete) and job.compatibleStations[station:GetWorkbenchID()] ) then
            claimCount = claimCount + 1

            if ( job.bRefund ) then
                for _, input in ipairs(job.inputs) do
                    refunded[#refunded + 1] = input
                end
            else
                completed[#completed + 1] = job

                for _, input in ipairs(job.inputs) do
                    destroy[#destroy + 1] = input.id
                end

                for class, count in pairs(resolveOutputs(client, station, job)) do
                    give[#give + 1] = {class = class, count = count, data = assembly}
                end

                for class, count in pairs(job.returns or {}) do
                    give[#give + 1] = {class = class, count = count}
                end

                for id, cost in pairs(job.toolWear) do
                    wear[id] = (wear[id] or 0) + cost
                end
            end
        else
            retained[#retained + 1] = job
        end
    end

    if ( claimCount == 0 ) then
        finish(character, callback, false, nil, "NOTHING_READY")
        return
    end

    state.jobs = retained
    local updates = {}
    local changed = {}
    for id, cost in pairs(wear) do
        id = tonumber(id)
        if ( cost > 0 ) then
            local row = rowSnapshot(id)
            local previous = marauth.durability:Resolve(id)
            row.data[MARAUTH_DATA_DURABILITY] = math.max(0, previous - cost)
            updates[#updates + 1] = {id = id, data = row.data}
            changed[id] = {previous = previous, value = row.data[MARAUTH_DATA_DURABILITY]}
        end
    end

    local restore = releaseTools(state)
    for _, row in ipairs(refunded) do
        restore[#restore + 1] = row
    end

    for _, row in ipairs(restore) do
        for _, update in ipairs(updates) do
            if ( update.id == row.id ) then
                row.data = update.data
            end
        end
    end

    local award = marauth.progression:StageCraftAwards(character, completed)
    local statements = stateStatements(character:GetID(), state)
    for _, statement in ipairs(award.statements) do
        statements[#statements + 1] = statement
    end

    character.inventory:Exchange({
        destroy = destroy,
        restore = restore,
        give = give,
        updates = updates,
        statements = statements,
        publish = function()
            CRAFTING:PublishState(character:GetID(), state)
            award.publish()

            for id, change in pairs(changed) do
                if ( IsValid(client) and client:GetCharacter() == character ) then
                    marauth.durability:Push(client, id, change.value)
                end

                hook.Run("OnItemDurabilityChanged", client, marauth.item.row:GetDefinition(id), id, change.value, change.previous, "crafting")
            end
        end,
    }, function(bSuccess, result, failure)
        if ( bSuccess and #completed > 0 and IsValid(client) and client:GetCharacter() == character ) then
            hook.Run("OnCraftingClaimed", client, station, completed)
        end

        finish(character, callback, bSuccess, result, failure)
    end)
end
