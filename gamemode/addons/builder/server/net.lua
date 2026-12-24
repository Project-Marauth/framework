local BUILDER = marauth.builder

local MAX_PAGE_BYTES = 7168
local SYNC_TIMEOUT = 15
local SYNC_WINDOW = 4

BUILDER.syncTransfers = BUILDER.syncTransfers or {}
BUILDER.syncSequence = BUILDER.syncSequence or 0
BUILDER.syncedClients = BUILDER.syncedClients or {}
BUILDER.mirrorClients = BUILDER.mirrorClients or {}
BUILDER.historySent = BUILDER.historySent or {}

--- Projects only the public mode settings, excluding server-side catalogue caches and cooldowns.
---@param client Player
---@return table
function BUILDER:ProjectState(client)
    local state = self:GetState(client)
    return {
        enabled = state.enabled == true,
        safety = state.safety == true,
        layer = state.layer or "base",
    }
end

--- Publishes mode controls immediately without waiting for layout delivery or its acknowledgements.
---@param client Player
function BUILDER:SyncState(client)
    if ( IsValid(client) ) then
        local state = self:ProjectState(client)

        net.Start("marauth.builder.state")
            net.WriteTable(state)
            net.WriteBool(false)
            net.WriteBool(false)
        net.Send(client)
    end
end

--- Reuses an acknowledged mirror or an active transfer when opening the editor again. The client is remembered as a mirror holder, so later edits reach it as deltas.
---@param client Player
---@param revision? number
---@param bForce? boolean
function BUILDER:RequestSync(client, revision, bForce)
    if ( !self:CanUse(client) or !self.layout ) then
        return
    end

    self.mirrorClients[client] = true
    self:SyncState(client)

    if ( self.syncTransfers[client] ) then
        return
    end

    if ( !bForce and self.syncedClients[client] and revision == (self.layout.revision or 0) ) then
        return
    end

    self:SyncTo(client)
end

--- Refreshes only one owner's protection flags without resending creative libraries or edit history.
---@param owner string
function BUILDER:SyncProtection(owner)
    if ( !self.layout ) then
        return
    end

    local changes = {}
    for _, collection in ipairs({ "placements", "zones" }) do
        for id, record in pairs(self.layout[collection]) do
            if ( record.owner == owner ) then
                changes[collection] = changes[collection] or {}
                changes[collection][id] = true
            end
        end
    end

    if ( !next(changes) ) then
        return
    end

    for _, client in player.Iterator() do
        if ( self.mirrorClients[client] and self:CanUse(client) ) then
            self:SyncTo(client, changes)
        end
    end
end

--- Projects the appearance used by client ghosts without server-only or unused material state.
---@param appearance? table
---@return table
function BUILDER:ProjectAppearance(appearance)
    appearance = appearance or {}
    local result = { skin = appearance.skin, color = appearance.color, scale = appearance.scale, bodygroups = {} }
    if ( isstring(appearance.material) ) then
        result.material = string.sub(appearance.material, 1, 256)
    end

    local count = 0
    for index, value in pairs(appearance.bodygroups or {}) do
        if ( count >= 64 ) then
            break
        end

        result.bodygroups[index] = value
        count = count + 1
    end

    return result
end

--- Splits projections by written byte size as well as count, measured by writing each page to a message that is then aborted.
---@param values table
---@param maximum number
---@return table
function BUILDER:Paginate(values, maximum)
    local pages = {}
    local function AppendPage(first, last)
        local slice = {}
        for i = first, last do
            slice[#slice + 1] = values[i]
        end

        net.Start("marauth.builder.sync")
        net.WriteTable(slice, true)
        local bytes = net.BytesWritten()
        net.Abort()

        if ( bytes <= MAX_PAGE_BYTES ) then
            pages[#pages + 1] = slice
            return true
        end

        if ( first >= last ) then
            return false
        end

        local middle = math.floor((first + last) * 0.5)

        return AppendPage(first, middle) and AppendPage(middle + 1, last)
    end

    for first = 1, math.max(1, #values), maximum do
        if ( !AppendPage(first, math.min(first + maximum - 1, #values)) ) then
            return nil, "@builder.server.record_too_large"
        end
    end

    return pages
end

--- Returns an explicit client-safe placement projection without gameplay or adapter state.
---@param record table
---@return table
function BUILDER:ProjectRecord(record)
    local entity = self.entities[record.id]
    local protector = self:GetProtector(record)
    local boundsMins, boundsMaxs
    local model = record.model
    if ( self.GetEditorBounds ) then
        local resolvedModel
        boundsMins, boundsMaxs, resolvedModel = self:GetEditorBounds(record)
        model = resolvedModel or model
    end

    local operations = {}
    for operation, bAllowed in pairs(self.GetEditorOperations and self:GetEditorOperations(record) or {}) do
        if ( !bAllowed ) then
            operations[operation] = false
        end
    end

    local projection = {
        id = record.id,
        class = record.class,
        model = model,
        name = record.name == record.class and record.config and record.config.name or record.name or record.class,
        kind = record.kind,
        pos = record.pos,
        ang = record.ang or angle_zero,
        owner = record.owner or "shared",
        creatorName = record.creatorName or "@builder.server.creator.shared_placement",
        ownerName = record.creatorName or "@builder.server.creator.shared_placement",
        layer = record.layer or "base",
        group = record.group,
        entity = IsValid(entity) and entity:EntIndex() or 0,
        appearance = self:ProjectAppearance(record.appearance),
        frozen = record.frozen != false,
        token = self.GetEditorToken and self:GetEditorToken("placements", record.id) or nil,
        editorType = self.ResolveEditorType and self:ResolveEditorType(record) or nil,
        operations = next(operations) and operations or nil,
        boundsMins = boundsMins,
        boundsMaxs = boundsMaxs,
        protected = IsValid(protector),
        protectorName = IsValid(protector) and protector:Nick() or nil,
        error = self.restoreErrors and self.restoreErrors[record.id],
    }
    hook.Run("MarauthBuilderProjectRecord", record, projection)

    return projection
end

--- Answers a build request without exposing server-owned adapter data.
---@param client Player
---@param bSuccess boolean
---@param message? string
function BUILDER:Respond(client, bSuccess, message)
    if ( IsValid(client) ) then
        net.Start("marauth.builder.result")
            net.WriteBool(bSuccess == true)
            net.WriteString(message or (bSuccess and "@builder.server.applied" or "@builder.server.edit_failed"))
        net.Send(client)
    end
end

--- Invalidates an incomplete mirror so the next edit requests a complete baseline.
---@param client Player
---@param message string
function BUILDER:FailSync(client, message)
    self.syncTransfers[client] = nil
    self.syncedClients[client] = nil
    self:Respond(client, false, message)
end

--- Returns snapshot summaries for the current map.
---@return table
function BUILDER:GetSnapshots()
    local directory = self:GetMapDirectory() .. "build_snapshots/"
    local names = file.Find(directory .. "*.json", "DATA")
    local snapshots = {}

    if ( self.snapshotIndexDirectory != directory ) then
        self.snapshotIndexDirectory = directory
        self.snapshotIndex = marauth.util:ReadJSON(self:GetMapDirectory() .. "build_snapshot_index.json", true) or {}
    end

    for _, filename in ipairs(names or {}) do
        if ( string.sub(filename, -13) == ".pending.json" ) then
            continue
        end

        local time = file.Time(directory .. filename, "DATA")
        local summary = self.snapshotIndex[filename]
        if ( !istable(summary) or summary.time != time ) then
            local snapshot = marauth.util:ReadJSON(directory .. filename, true)
            if ( snapshot ) then
                summary = { name = string.StripExtension(filename), time = time, count = table.Count(snapshot.placements or {}) }
                self.snapshotIndex[filename] = summary
            end
        end

        if ( istable(summary) ) then
            snapshots[#snapshots + 1] = summary
        end
    end

    return snapshots
end

--- Coalesces changed mirror identifiers without retaining server-owned authored records.
---@param patch table
---@param changes? table
---@return table
function BUILDER:CollectSyncChanges(patch, changes)
    changes = changes or {}
    changes.history = changes.history or {}

    for _, change in ipairs(patch) do
        changes[change.collection] = changes[change.collection] or {}
        changes[change.collection][change.id] = true
    end

    return changes
end

--- Sends a full initial mirror or only changed projections, coalescing edits during delivery. A delta carries only the history entries the client has not been sent yet, as `historyAppend`, instead of the last hundred again.
---@param client Player
---@param changes? table
function BUILDER:SyncTo(client, changes)
    if ( !self:CanUse(client) or !self.layout ) then
        return
    end

    if ( self.syncTransfers[client] ) then
        local transfer = self.syncTransfers[client]
        if ( !changes or changes.layers ) then
            transfer.bDirty = true
        else
            transfer.changes = transfer.changes or {}
            for collection, ids in pairs(changes) do
                transfer.changes[collection] = transfer.changes[collection] or {}

                for id in pairs(ids) do
                    transfer.changes[collection][id] = true
                end
            end
        end

        return
    end

    local bFull = !changes or changes.layers != nil or !self.syncedClients[client]
    local records = {}

    for _, record in SortedPairs(self.layout.placements) do
        if ( bFull or changes.placements and changes.placements[record.id] ) then
            records[#records + 1] = self:ProjectRecord(record)
        end
    end

    for _, zone in SortedPairs(self.layout.zones) do
        if ( !bFull and !(changes.zones and changes.zones[zone.id]) ) then
            continue
        end

        local protector = self:GetProtector(zone)
        records[#records + 1] = {
            id = zone.id,
            name = zone.name,
            kind = "zone",
            class = "zone_" .. tostring(zone.type),
            pos = zone.center or zone.origin or zone.mins and (zone.mins + zone.maxs) * 0.5,
            ang = angle_zero,
            owner = zone.owner or "shared",
            creatorName = zone.creatorName or "@builder.server.creator.shared_zone",
            layer = zone.layer or "base",
            protected = IsValid(protector),
            protectorName = IsValid(protector) and protector:Nick() or nil,
        }
    end

    if ( !bFull ) then
        for _, collection in ipairs({ "placements", "zones" }) do
            for id in pairs(changes[collection] or {}) do
                if ( !self.layout[collection][id] ) then
                    records[#records + 1] = { id = id, removed = true }
                end
            end
        end
    end

    local history = {}
    local historyCount = #self.layout.history
    local sentCount = self.historySent[client]
    local bAppendHistory = !bFull and isnumber(sentCount) and sentCount <= historyCount

    for i = math.max(1, historyCount - 99, bAppendHistory and sentCount + 1 or 1), historyCount do
        local entry = self.layout.history[i]
        history[#history + 1] = { id = entry.id, label = entry.label, actor = entry.actor, name = entry.name, time = entry.time, count = #entry.patch }
    end

    local prefabs = {}

    for _, prefab in SortedPairs(self.prefabs or {}) do
        if ( !bFull ) then
            break
        end

        local preview = {}

        for i, record in ipairs(prefab.records) do
            preview[i] = { id = record.id, class = record.class, model = record.model, pos = record.pos, ang = record.ang, appearance = self:ProjectAppearance(record.appearance) }
            hook.Run("MarauthBuilderProjectRecord", record, preview[i])
        end

        prefabs[#prefabs + 1] = { id = prefab.id, name = prefab.name, count = #preview, preview = preview }
    end

    local metadata = { saveStatus = self.saveStatus or "@builder.server.save.saved", revision = self.layout.revision or 0 }
    local pages = self:Paginate(records, MARAUTH_BUILDER_SYNC_PAGE)

    if ( !pages ) then
        self:FailSync(client, "@builder.server.placement_too_large")
        return
    end

    local streams = { { "builder.state", self:ProjectState(client) } }

    for page, slice in ipairs(pages) do
        streams[#streams + 1] = { bFull and "builder.sync" or "builder.delta", page, #pages, slice, page == 1 and metadata or nil, n = 5 }
    end

    local layers = {}
    local groups = {}

    for _, layer in SortedPairs(self.layout.layers) do
        layers[#layers + 1] = layer
    end

    for _, group in SortedPairs(self.layout.groups) do
        groups[#groups + 1] = group
    end

    local summaries = {}
    for _, prefab in ipairs(prefabs) do
        summaries[#summaries + 1] = { id = prefab.id, name = prefab.name, count = prefab.count }
    end

    local libraries = {}
    if ( bFull or changes.history ) then
        if ( !bAppendHistory ) then
            libraries.history = history
        elseif ( #history > 0 ) then
            libraries.historyAppend = history
        end

        self.historySent[client] = historyCount
    end

    if ( bFull ) then
        libraries.layers = layers
        libraries.groups = groups
        libraries.prefabs = summaries
        libraries.snapshots = self:GetSnapshots()
    elseif ( changes.groups ) then
        libraries.groups = groups
    end

    for key, values in pairs(libraries) do
        local metadataPages = self:Paginate(values, 12)

        if ( !metadataPages ) then
            self:FailSync(client, marauth.language:Pack("builder.server.metadata_too_large", key))
            return
        end

        for page, slice in ipairs(metadataPages) do
            streams[#streams + 1] = { "builder.metadata", page, #metadataPages, key, slice }
        end
    end

    for _, prefab in ipairs(prefabs) do
        local previewPages = self:Paginate(prefab.preview, MARAUTH_BUILDER_SYNC_PAGE)

        if ( !previewPages ) then
            self:FailSync(client, marauth.language:Pack("builder.server.prefab_too_large", tostring(prefab.name)))
            return
        end

        for page, slice in ipairs(previewPages) do
            streams[#streams + 1] = { "builder.prefab", prefab.id, page, #previewPages, slice }
        end
    end

    self.syncSequence = self.syncSequence + 1
    self.syncTransfers[client] = { id = self.syncSequence, index = 1, streams = streams, inFlight = {}, outstanding = 0 }
    self:SendSyncPage(client)
end

--- Sends a bounded window so full-layout delivery does not require one round trip for every page.
---@param client Player
function BUILDER:SendSyncPage(client)
    local transfer = self.syncTransfers[client]
    if ( !transfer ) then
        return
    end

    if ( !IsValid(client) or !self:CanUse(client) ) then
        self.syncTransfers[client] = nil
        self.syncedClients[client] = nil
        return
    end

    if ( !transfer.inFlight ) then
        self.syncTransfers[client] = nil
        self.syncedClients[client] = nil
        self:SyncTo(client)
        return
    end

    while ( transfer.outstanding < SYNC_WINDOW and transfer.index <= #transfer.streams ) do
        local index = transfer.index
        if ( !self:SendSyncStream(client, transfer, index) ) then
            return
        end

        transfer.index = index + 1
    end

    if ( transfer.index > #transfer.streams and transfer.outstanding == 0 ) then
        self.syncTransfers[client] = nil
        self.syncedClients[client] = true

        if ( transfer.bDirty ) then
            self:SyncTo(client)
        elseif ( transfer.changes ) then
            self:SyncTo(client, transfer.changes)
        end
    end
end

--- Sends one validated stream while retaining its acknowledgement slot until delivery or timeout.
---@param client Player
---@param transfer table
---@param index number
---@return boolean
function BUILDER:SendSyncStream(client, transfer, index)
    local stream = transfer.streams[index]
    local name = stream[1]

    if ( name == "builder.state" ) then
        stream[2] = self:ProjectState(client)
    end

    if ( (name == "builder.sync" or name == "builder.delta") and stream[2] == 1 ) then
        stream[5].saveStatus = self.saveStatus or "@builder.server.save.saved"
    end

    transfer.inFlight[index] = true
    transfer.outstanding = transfer.outstanding + 1

    if ( name == "builder.state" ) then
        net.Start("marauth.builder.state")
            net.WriteTable(stream[2])
            net.WriteBool(transfer.id != nil)
            if ( transfer.id != nil ) then
                net.WriteUInt(transfer.id, 32)
            end
            net.WriteBool(index != nil)
            if ( index != nil ) then
                net.WriteUInt(index, 32)
            end
        net.Send(client)
    elseif ( name == "builder.sync" ) then
        net.Start("marauth.builder.sync")
            net.WriteUInt(stream[2], 32)
            net.WriteUInt(stream[3], 32)
            net.WriteTable(stream[4], true)
            net.WriteBool(stream[5] != nil)
            if ( stream[5] != nil ) then
                net.WriteTable(stream[5])
            end
            net.WriteUInt(transfer.id, 32)
            net.WriteUInt(index, 32)
        net.Send(client)
    elseif ( name == "builder.delta" ) then
        net.Start("marauth.builder.delta")
            net.WriteUInt(stream[2], 32)
            net.WriteUInt(stream[3], 32)
            net.WriteTable(stream[4], true)
            net.WriteBool(stream[5] != nil)
            if ( stream[5] != nil ) then
                net.WriteTable(stream[5])
            end
            net.WriteUInt(transfer.id, 32)
            net.WriteUInt(index, 32)
        net.Send(client)
    elseif ( name == "builder.metadata" ) then
        net.Start("marauth.builder.metadata")
            net.WriteUInt(stream[2], 32)
            net.WriteUInt(stream[3], 32)
            net.WriteString(stream[4])
            net.WriteTable(stream[5], true)
            net.WriteUInt(transfer.id, 32)
            net.WriteUInt(index, 32)
        net.Send(client)
    elseif ( name == "builder.prefab" ) then
        net.Start("marauth.builder.prefab")
            net.WriteString(stream[2])
            net.WriteUInt(stream[3], 32)
            net.WriteUInt(stream[4], 32)
            net.WriteTable(stream[5], true)
            net.WriteUInt(transfer.id, 32)
            net.WriteUInt(index, 32)
        net.Send(client)
    end

    timer.Simple(SYNC_TIMEOUT, function()
        if ( self.syncTransfers[client] == transfer and transfer.inFlight[index] ) then
            self.syncTransfers[client] = nil
            self.syncedClients[client] = nil
        end
    end)

    return true
end

--- Advances only the current recipient's acknowledged page and coalesces edits made during delivery.
---@param client Player
---@param id number
---@param index number
function BUILDER:AcknowledgeSync(client, id, index)
    local transfer = self.syncTransfers[client]
    if ( !transfer or !isnumber(id) or !isnumber(index) or transfer.id != id or !transfer.inFlight or !transfer.inFlight[index] ) then
        return
    end

    transfer.inFlight[index] = nil
    transfer.outstanding = transfer.outstanding - 1

    if ( transfer.bScheduled ) then
        return
    end

    transfer.bScheduled = true
    timer.Simple(0, function()
        if ( self.syncTransfers[client] == transfer ) then
            transfer.bScheduled = false
            self:SendSyncPage(client)
        end
    end)
end

--- Refreshes authorized mirrors with a coalesced edit delta or a requested full synchronization. Only clients that have asked for a mirror receive one.
---@param patch? table
---@param affectedPlacements? table
function BUILDER:SyncAll(patch, affectedPlacements)
    local changes = patch and self:CollectSyncChanges(patch)
    if ( changes and affectedPlacements ) then
        changes.placements = changes.placements or {}
        for id in pairs(affectedPlacements) do
            changes.placements[id] = true
        end
    end

    for _, client in player.Iterator() do
        if ( !self.mirrorClients[client] ) then
            continue
        end

        if ( self:CanUse(client) ) then
            self:SyncTo(client, changes)
        end
    end
end

--- Updates persistence feedback independently of layout and library delivery.
function BUILDER:SyncSaveStatus()
    for _, client in player.Iterator() do
        if ( self:CanUse(client) ) then
            net.Start("marauth.builder.save_status")
                net.WriteString(self.saveStatus or "@builder.server.save.saved")
            net.Send(client)
        end
    end
end

--- Routes validated requests through the shared mutation authority.
---@param client Player
---@param action string
---@param data table
function BUILDER:HandleAction(client, action, data)
    if ( !self:CanUse(client) ) then
        return
    end

    if ( !isstring(action) or #action > 40 or !istable(data) ) then
        return
    end

    local state = self:GetState(client)
    if ( (state.nextAction or 0) > CurTime() ) then
        self:Respond(client, false, "@builder.server.wait_action")
        return
    end

    state.nextAction = CurTime() + 0.1

    self.actionClient = client
    local bCalled, bSuccess, reason = pcall(self.RunAction, self, client, action, data)
    self.actionClient = nil

    if ( action != "request" ) then
        self:Respond(client, bCalled and bSuccess, bCalled and reason or tostring(bSuccess))
    end
end

net.Receive("marauth.builder.action", function(len, client)
    local action = net.ReadString()
    local data = net.ReadTable()

    BUILDER:HandleAction(client, action, data)
end)

net.Receive("marauth.builder.sync_ack", function(len, client)
    local id = net.ReadUInt(32)
    local index = net.ReadUInt(32)

    BUILDER:AcknowledgeSync(client, id, index)
end)
