local CRAFTING = marauth.crafting
local STATION_MISS_RETRY = 0.5
CRAFTING.attendance = CRAFTING.attendance or {}
CRAFTING.stationEntities = CRAFTING.stationEntities or {}
CRAFTING.stationMisses = CRAFTING.stationMisses or {}
CRAFTING.disconnectRequested = CRAFTING.disconnectRequested or {}
CRAFTING.worldEntities = CRAFTING.worldEntities or {}
CRAFTING.sessions = CRAFTING.sessions or {}
CRAFTING.dropStates = CRAFTING.dropStates or {}
CRAFTING.consumedDrops = CRAFTING.consumedDrops or {}
CRAFTING.deletedCharacters = CRAFTING.deletedCharacters or {}

--- Migrates unproven legacy timers to original-row refunds rather than awarding unattended completion.
function CRAFTING:MigrateState(state)
    local bChanged = state.version != 2
    state.version = 2
    state.worldDrops = state.worldDrops or {}
    state.research = state.research or {}

    for _, job in ipairs(state.jobs) do
        if ( job.version != 2 ) then
            job.version = 2
            job.progress = 0
            job.bComplete = false
            job.bRefund = true
            job.refundReason = "LEGACY_ATTENDANCE"
            job.startTime = nil
            job.finishTime = nil
            bChanged = true
        end
    end

    return bChanged
end

--- Captures a durable physical bench identity; entity indexes never identify saved stations.
function CRAFTING:GetStationBinding(station)
    if ( station.craftingBinding and self:MatchesBinding(station.craftingBinding, station) ) then
        self.stationEntities[self:BindingKey(station.craftingBinding)] = station
        return table.Copy(station.craftingBinding)
    end

    local position = station:GetPos()
    local binding = {
        map = game.GetMap(),
        id = station:GetWorkbenchID(),
        class = station:GetClass(),
        position = {
            x = position.x,
            y = position.y,
            z = position.z
        },
        placementID = station.craftingStationKey or station.marauthBuilderID,
    }

    self.stationEntities[self:BindingKey(binding)] = station
    station.craftingBinding = table.Copy(binding)

    return binding
end

--- Produces a stable map/group/placement or class/position key for reserved tools and jobs.
function CRAFTING:BindingKey(binding)
    if ( !istable(binding) or !istable(binding.position) ) then
        return ""
    end

    local position = binding.position

    return table.concat({binding.map, binding.id, binding.class, tostring(binding.placementID or ""), math.Round(position.x, 2), math.Round(position.y, 2), math.Round(position.z, 2)}, ":")
end

--- Checks the exact accepted bench binding rather than accepting another compatible bench.
function CRAFTING:MatchesBinding(binding, station)
    if ( !istable(binding) or !IsValid(station) or station.bCraftingStation != true or !isfunction(station.GetWorkbenchID) or binding.map != game.GetMap() ) then
        return false
    end

    if ( binding.id != station:GetWorkbenchID() or binding.class != station:GetClass() ) then
        return false
    end

    if ( binding.placementID and binding.placementID != (station.craftingStationKey or station.marauthBuilderID) ) then
        return false
    end

    local cached = self.stationEntities[self:BindingKey(binding)]
    if ( IsValid(cached) ) then
        return cached == station
    end

    if ( binding.placementID ) then
        return true
    end

    local position = binding.position

    return istable(position) and station:GetPos():DistToSqr(Vector(position.x, position.y, position.z)) <= 1
end

--- Finds only a station matching the saved physical binding, failing closed on ambiguous placements.
function CRAFTING:ResolveStation(binding)
    local key = self:BindingKey(binding)
    local cached = self.stationEntities[key]
    if ( self:MatchesBinding(binding, cached) ) then
        return cached
    end

    if ( !istable(binding) or binding.map != game.GetMap() ) then
        return nil
    end

    if ( ( self.stationMisses[key] or 0 ) > CurTime() ) then
        return nil
    end

    local match

    for _, station in ipairs(ents.FindByClass(binding.class)) do
        if ( self:MatchesBinding(binding, station) ) then
            if ( match ) then
                self.stationMisses[key] = CurTime() + STATION_MISS_RETRY

                return nil
            end

            match = station
        end
    end

    self.stationEntities[key] = match

    if ( !match ) then
        self.stationMisses[key] = CurTime() + STATION_MISS_RETRY
    end

    return match
end

--- Determines attendance from the current character, exact accepted bench and server interaction gates.
function CRAFTING:AttendanceStatus(character, job)
    local client = character:GetPlayer()
    if ( !IsValid(client) or client:GetCharacter() != character or self.disconnectRequested[character:GetID()] ) then
        return false, "OWNER_ABSENT"
    end

    local station = self:ResolveStation(job.stationBinding)
    if ( !IsValid(station) ) then
        return false, "STATION_MISSING"
    end

    local bAllowed, _, code = self:CanUseStation(client, station)
    if ( !bAllowed ) then
        return false, code == "TOO_FAR" and "AWAY" or code or "INTERACTION_BLOCKED", station
    end

    return true, nil, station
end

--- Reports explicit completion and attended FIFO state without deriving output readiness from wall-clock deadlines.
function CRAFTING:GetJobStatus(character, job)
    if ( job.bRefund ) then
        return "refund"
    end

    if ( job.bComplete ) then
        return "complete"
    end

    for _, earlier in ipairs((self.states[character:GetID()] or {}).jobs or {}) do
        if ( earlier.id == job.id ) then
            break
        end

        if ( !earlier.bRefund and !earlier.bComplete ) then
            return "queued", "QUEUED"
        end
    end

    local bAllowed, reason = self:AttendanceStatus(character, job)
    local runtime = self.attendance[character:GetID()]
    if ( bAllowed and runtime and runtime.jobID == job.id and runtime.bSaveFailed ) then
        return "paused", "SAVE_FAILED"
    end

    return bAllowed and "running" or "paused", reason
end

--- Sends an owner-only refresh without opening or navigating the client's workspace.
function CRAFTING:RefreshProgress(character, station)
    local client = character:GetPlayer()
    if ( !IsValid(client) or client:GetCharacter() != character ) then
        return
    end

    local context = self.sessions[character:GetID()] or station

    local payload = {
        characterID = character:GetID(),
        station = IsValid(context) and context or nil,
        queue = self:QueueSnapshot(character, context),
        serverTime = os.time()
    }

    net.Start("marauth.crafting.progress")
        net.WriteTable(payload)
    net.Send(client)
end

--- Samples attendance and atomically checkpoints at most one second of proven nearby work per sample.
function CRAFTING:TickCharacter(character)
    local charID = character:GetID()
    local state = self.states[charID]
    if ( !state or !character.inventory ) then
        return
    end

    if ( state.version != 2 ) then
        self:RefundMissing(character)
        return
    end

    self:DrainDisconnect(character)
    local runtime = self.attendance[charID] or {
        sampleTime = CurTime()
    }

    self.attendance[charID] = runtime
    local delta = math.Clamp(CurTime() - runtime.sampleTime, 0, 1)
    runtime.sampleTime = CurTime()
    local job

    for _, entry in ipairs(state.jobs) do
        if ( !entry.bRefund and !entry.bComplete ) then
            job = entry
            break
        end
    end

    if ( !job ) then
        runtime.bActive = false
        return
    end

    local bActive, reason, station = self:AttendanceStatus(character, job)
    local bWasActive = runtime.bActive and runtime.jobID == job.id
    local bChanged = runtime.bActive != bActive or runtime.jobID != job.id or runtime.reason != reason
    runtime.bActive = bActive
    runtime.jobID = job.id
    runtime.reason = reason

    if ( self.pending[charID] or character.inventory.bAtomicExchange ) then
        runtime.credit = 0
        return
    end

    if ( !bActive or !bWasActive ) then
        runtime.credit = 0

        if ( bChanged ) then
            self:RefreshProgress(character, station or runtime.station)
        end

        runtime.station = station or runtime.station
        return
    end

    runtime.station = station
    runtime.credit = (runtime.credit or 0) + delta
    if ( runtime.credit < 1 and job.progress + runtime.credit < job.duration ) then
        return
    end

    local updated = table.Copy(state)
    local amount = runtime.credit
    runtime.credit = 0

    for _, entry in ipairs(updated.jobs) do
        if ( entry.id == job.id ) then
            entry.progress = math.min(entry.duration, entry.progress + amount)
            entry.bComplete = entry.progress >= entry.duration
            break
        end
    end

    self.pending[charID] = true

    marauth.database:Batch(self:StateStatements(charID, updated), function(_, bSuccess)
        CRAFTING.pending[charID] = nil
        runtime.bSaveFailed = !bSuccess

        if ( bSuccess ) then
            CRAFTING:PublishState(charID, updated)
            CRAFTING:RefreshProgress(character, station)
        end

        CRAFTING:DrainDisconnect(character)
    end)
end

--- Advances only loaded owners and retries committed world-drop intents without consuming them on failed spawns.
function CRAFTING:Tick()
    for charID in pairs(self.states) do
        local character = marauth.character.stored[charID]
        if ( character ) then
            self:TickCharacter(character)
            local runtime = self.attendance[charID]
            if ( runtime and #((self.states[charID] or {}).jobs or {}) > 0 and (runtime.nextRefresh or 0) <= CurTime() ) then
                runtime.nextRefresh = CurTime() + 2
                self:RefreshProgress(character, runtime.station)
            end
        end

        self:RecoverWorldDrops(charID, self.states[charID])
    end

    for charID, state in pairs(self.dropStates) do
        if ( !self.states[charID] ) then
            self:RecoverWorldDrops(charID, state)
        end
    end

    for token, consumed in pairs(self.consumedDrops) do
        if ( (consumed.retryAt or 0) <= CurTime() ) then
            consumed.retryAt = CurTime() + 1
            self:OnWorldItemPickedUp(consumed.id, token)
        end
    end
end

--- Spawns a committed journal row once, retaining missing or unspawnable originals for retry.
function CRAFTING:RecoverWorldDrops(charID, state)
    if ( self.deletedCharacters[charID] ) then
        return
    end

    if ( self.dropBudgetFrame != FrameNumber() ) then
        self.dropBudgetFrame = FrameNumber()
        self.dropSpawnBudget = 16
    end

    state = self.states[charID] or self.dropStates[charID] or state
    if ( !self.pending[charID] ) then
        self:PruneWorldDrops(charID, state)
    end

    for _, drop in ipairs(state.worldDrops or {}) do
        local row = marauth.item.row:Get(drop.id)
        local entity = self.worldEntities[drop.token]
        if ( row and marauth.item:Get(drop.class) and row.class == drop.class and row.invID == 0 and row.data["transaction.worldDrop"] == drop.token and !IsValid(entity) and drop.map == game.GetMap() ) then
            if ( self.dropSpawnBudget <= 0 ) then
                return
            end

            self.dropSpawnBudget = self.dropSpawnBudget - 1
            local position = drop.position
            self.worldEntities[drop.token] = marauth.item.world:Spawn(drop.class, drop.id, table.Copy(row.data), Vector(position.x, position.y, position.z))
        end
    end
end

--- Removes consumed journal entries from the latest committed state using the atomic pickup token, including equipped owner-zero rows.
function CRAFTING:PruneWorldDrops(charID, state, consumedID, consumedToken)
    if ( self.pending[charID] or self.deletedCharacters[charID] ) then
        return
    end

    local source = self.states[charID] or self.dropStates[charID] or state
    local bStale = false
    for _, drop in ipairs(source.worldDrops or {}) do
        local row = marauth.item.row:Get(drop.id)
        if ( (drop.id == consumedID and drop.token == consumedToken) or (row and row.data["transaction.worldDrop"] != drop.token) ) then
            bStale = true
            break
        end
    end

    if ( !bStale ) then
        if ( consumedToken ) then
            self.consumedDrops[consumedToken] = nil
        end

        return
    end

    local updated = table.Copy(source)
    local bChanged = false
    local removedTokens = {}
    local bProofFound = false
    for index = #(updated.worldDrops or {}), 1, -1 do
        local drop = updated.worldDrops[index]
        local row = marauth.item.row:Get(drop.id)

        if ( drop.id == consumedID and drop.token == consumedToken ) then
            bProofFound = true
        end

        if ( (drop.id == consumedID and drop.token == consumedToken) or (row and row.data["transaction.worldDrop"] != drop.token) ) then
            self.worldEntities[drop.token] = nil
            removedTokens[#removedTokens + 1] = drop.token
            table.remove(updated.worldDrops, index)
            bChanged = true
        end
    end

    if ( consumedToken and !bProofFound ) then
        self.consumedDrops[consumedToken] = nil
    end

    if ( !bChanged ) then
        return
    end

    self.pending[charID] = true

    marauth.database:Batch(self:StateStatements(charID, updated), function(_, bSaved)
        CRAFTING.pending[charID] = nil

        if ( bSaved and CRAFTING.states[charID] ) then
            CRAFTING:PublishState(charID, updated)
        end

        if ( bSaved and !CRAFTING.states[charID] ) then
            CRAFTING.dropStates[charID] = #updated.worldDrops > 0 and updated or nil
        end

        if ( bSaved ) then
            for _, token in ipairs(removedTokens) do
                CRAFTING.consumedDrops[token] = nil
            end
        end
    end)
end

--- Queues unfinished work for original-row world release after any in-flight mutation settles.
function CRAFTING:DisconnectCharacter(character)
    if ( !istable(character) ) then
        return
    end

    self.disconnectRequested[character:GetID()] = character
    self.attendance[character:GetID()] = nil
    self:DrainDisconnect(character)
end

--- Cancels every loaded character queue owned by the departing account, including characters switched away from earlier.
function CRAFTING:DisconnectPlayer(client)
    local steamID64 = client:SteamID64()
    for charID, character in pairs(marauth.character.stored) do
        if ( character.steamID64 == steamID64 and (self.states[charID] or self.pending[charID]) ) then
            self:DisconnectCharacter(character)
        end
    end
end

--- Places individual original rows above the bench's top face in a bounded grid rather than inside its collider.
function CRAFTING:GetDropPosition(station, index)
    local minimum, maximum = station:WorldSpaceAABB()
    local center = station:WorldSpaceCenter()
    local column = (index - 1) % 5 - 2
    local row = math.floor((index - 1) / 5) % 5 - 2
    local layer = math.floor((index - 1) / 25) % 3
    local spacingX = math.min(12, math.max(2, (maximum.x - minimum.x) / 6))
    local spacingY = math.min(12, math.max(2, (maximum.y - minimum.y) / 6))

    return Vector(center.x + column * spacingX, center.y + row * spacingY, maximum.z + 12 + layer * 12)
end

--- Releases unfinished input rows and unreferenced tools at their exact bench, with durable refunds for unavailable benches.
function CRAFTING:DrainDisconnect(character)
    local charID = character:GetID()
    if ( !self.disconnectRequested[charID] or self.pending[charID] or !self.states[charID] or !character.inventory or character.inventory.bAtomicExchange ) then
        return
    end

    local state = table.Copy(self.states[charID])
    self:MigrateState(state)
    local retained = {}
    local rows = {}
    local release = {}
    local updates = {}
    local referenced = {}

    local function addDrop(input, binding, station)
        local row = marauth.item.row:Get(input.id)
        local definition = row and marauth.item:Get(row.class)
        if ( !row or !definition or definition.permanent or definition.soulBound or row.invID != 0 or row.data["transaction.inventory"] != character.inventory.id ) then
            return false
        end

        local position = CRAFTING:GetDropPosition(station, #rows + 1)
        local token = charID .. ":" .. input.id .. ":" .. util.CRC(tostring(os.time()) .. ":" .. tostring(SysTime()))
        local data = table.Copy(row.data)
        data["transaction.worldDrop"] = token
        release[#release + 1] = input.id
        updates[#updates + 1] = {
            id = input.id,
            data = data
        }

        rows[#rows + 1] = {
            id = input.id,
            class = row.class,
            token = token,
            map = binding.map,
            position = {
                x = position.x,
                y = position.y,
                z = position.z
            }
        }

        return true
    end

    for _, job in ipairs(state.jobs) do
        local station = self:ResolveStation(job.stationBinding)
        local bDroppable = !job.bComplete and IsValid(station)
        for _, input in ipairs(job.inputs) do
            local definition = marauth.item:Get(input.class)
            local row = marauth.item.row:Get(input.id)
            if ( !definition or definition.permanent or definition.soulBound or !row or row.class != input.class or row.invID != 0 or row.data["transaction.inventory"] != character.inventory.id ) then
                bDroppable = false
            end
        end

        for _, id in ipairs(job.tools) do
            local row = marauth.item.row:Get(id)
            local definition = row and marauth.item:Get(row.class)
            if ( !definition or definition.permanent or definition.soulBound or row.invID != 0 or row.data["transaction.inventory"] != character.inventory.id ) then
                bDroppable = false
            end
        end

        if ( bDroppable ) then
            for _, input in ipairs(job.inputs) do
                addDrop(input, job.stationBinding, station)
            end
        else
            if ( !job.bComplete ) then
                job.bRefund = true
                job.refundReason = "OWNER_DISCONNECTED"
            end

            retained[#retained + 1] = job

            for _, id in ipairs(job.tools) do
                referenced[id] = true
            end
        end
    end

    local tools = {}
    for _, tool in ipairs(state.tools) do
        local station = self:ResolveStation(tool.stationBinding)
        if ( referenced[tool.id] or !IsValid(station) or !addDrop(tool, tool.stationBinding, station) ) then
            tools[#tools + 1] = tool
        end
    end

    state.jobs = retained
    state.tools = tools

    for _, drop in ipairs(rows) do
        state.worldDrops[#state.worldDrops + 1] = drop
    end

    self.pending[charID] = true

    character.inventory:Exchange({
        release = release,
        updates = updates,
        statements = self:StateStatements(charID, state),
        publish = function() CRAFTING:PublishState(charID, state) end,
    }, function(bSuccess)
        CRAFTING.pending[charID] = nil

        if ( bSuccess ) then
            CRAFTING.disconnectRequested[charID] = nil
            CRAFTING:RecoverWorldDrops(charID, state)
        end
    end)
end

--- Loads durable drop journals for offline owners after startup without creating replacement rows.
function CRAFTING:RecoverPersistentDrops()
    if ( !self.bPersistenceReady or self.bRecoveringDrops ) then
        return
    end

    self.bRecoveringDrops = true
    local query = marauth.mysql:Select(marauth.database:Table("crafting"))
    query:Callback(function(result, bSuccess)
        CRAFTING.bRecoveringDrops = nil

        if ( bSuccess == false ) then
            return
        end

        for _, record in ipairs(result or {}) do
            local state = util.JSONToTable(record.state)
            local charID = tonumber(record.charID)
            if ( CRAFTING.deletedCharacters[charID] ) then
                continue
            end

            if ( istable(state) and istable(state.worldDrops) and #state.worldDrops > 0 ) then
                local ids = {}
                for _, drop in ipairs(state.worldDrops) do
                    ids[#ids + 1] = drop.id
                end

                marauth.item.row:HydrateMany(ids, function(bHydrated)
                    if ( bHydrated ) then
                        CRAFTING.dropStates[charID] = state
                        CRAFTING:RecoverWorldDrops(charID, state)
                    end
                end)
            end
        end
    end)

    query:Execute()
end

--- Removes only the matching durable drop journal after the shared world pickup transaction has committed.
function CRAFTING:OnWorldItemPickedUp(rowID, token)
    local charID = isstring(token) and tonumber(string.match(token, "^(%d+):"))
    if ( !charID ) then
        return
    end

    if ( self.deletedCharacters[charID] ) then
        self.consumedDrops[token] = nil
        return
    end

    self.consumedDrops[token] = self.consumedDrops[token] or {
        id = rowID,
        charID = charID
    }

    if ( self.pending[charID] ) then
        return
    end

    if ( self.states[charID] ) then
        self:PruneWorldDrops(charID, self.states[charID], rowID, token)
        return
    end

    local query = marauth.mysql:Select(marauth.database:Table("crafting"))
    query:Where("charID", charID)

    query:Callback(function(result, bSuccess)
        if ( bSuccess == false ) then
            return
        end

        local record = result and result[1]
        local state = record and util.JSONToTable(record.state)
        if ( istable(state) ) then
            CRAFTING:PruneWorldDrops(charID, state, rowID, token)
        end

        if ( !record ) then
            CRAFTING.consumedDrops[token] = nil
        end
    end)

    query:Execute()
end
