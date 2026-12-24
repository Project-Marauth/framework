--- Client state and paged mirrors for live map authoring.
---@realm client

local BUILDER = marauth.builder

BUILDER.mirror = BUILDER.mirror or {}
BUILDER.metadata = BUILDER.metadata or {}
BUILDER.selection = BUILDER.selection or {}
BUILDER.selectionOrder = BUILDER.selectionOrder or {}
BUILDER.state = BUILDER.state or {
    enabled = false,
    safety = false,
    layer = "base",
}

local incoming
local incomingMetadata = {}
local incomingPrefabs = {}
local METADATA_KEYS = {
    layers = true,
    groups = true,
    prefabs = true,
    history = true,
    historyAppend = true,
    snapshots = true,
}


--- Requests a validated build action from the server.
---@param action string Action identifier.
---@param data? table Action arguments.
function BUILDER:SendAction(action, data)
    if ( !self:CanUse(LocalPlayer()) ) then
        return
    end

    net.Start("marauth.builder.action")
        net.WriteString(action)
        net.WriteTable(data or {})
    net.SendToServer()
end

--- Requests missing layout data while retaining an acknowledged mirror when reopening the editor.
---@param bForce? boolean
function BUILDER:Request(bForce)
    self:SendAction("request", { revision = self.metadata.revision, force = bForce == true })
end

--- Returns the last complete layout received from the server.
---@return table records
function BUILDER:GetMirror()
    return self.mirror
end

--- Returns a mirrored placement by stable identifier.
---@param id string Placement identifier.
---@return table|nil record
function BUILDER:GetRecord(id)
    for i = 1, #self.mirror do
        if ( self.mirror[i].id == id ) then
            return self.mirror[i]
        end
    end
end

--- Resolves a live entity to its saved placement.
---@param entity Entity Live entity.
---@return table|nil record
function BUILDER:GetEntityRecord(entity)
    if ( !IsValid(entity) or entity:IsWorld() ) then
        return
    end

    local id = entity:GetNW2String("builder.id", "")
    if ( id != "" ) then
        return self:GetRecord(id)
    end
end

--- Offers authoring only for ordinary world objects, including unowned ground weapons.
---@param entity Entity
---@return boolean
function BUILDER:CanOfferAdoption(entity)
    if ( !IsValid(entity) or entity:IsWorld() or entity:CreatedByMap() or entity:IsPlayer() ) then
        return false
    end

    if ( self:IsInternalClass(entity:GetClass()) or entity.marauthBuildHelper or entity.DoNotDuplicate or entity.DisableDuplicator ) then
        return false
    end

    if ( entity:IsWeapon() ) then
        if ( IsValid(entity:GetOwner()) ) then
            return false
        end

        local parent = entity:GetParent()
        if ( IsValid(parent) and (parent:IsPlayer() or parent:IsNPC() or parent.marauthBuildHelper) ) then
            return false
        end
    end

    return true
end

--- Returns the selected placement IDs in selection order, with the reference object first.
---@return table ids
function BUILDER:GetSelected()
    local ids = {}

    for i = 1, #self.selectionOrder do
        local id = self.selectionOrder[i]
        local record = self:GetRecord(id)
        if ( self.selection[id] and record and record.kind != "zone" ) then
            ids[#ids + 1] = id
        end
    end

    return ids
end

--- Adds or removes one placement from the local selection.
---@param id string Placement identifier.
---@param bSelected? boolean Explicit selection state, otherwise toggles.
function BUILDER:Select(id, bSelected)
    local record = self:GetRecord(id)
    if ( !record or record.kind == "zone" ) then
        return
    end

    if ( bSelected == nil ) then
        bSelected = !self.selection[id]
    end

    self.selection[id] = bSelected or nil
    table.RemoveByValue(self.selectionOrder, id)

    if ( bSelected ) then
        self.selectionOrder[#self.selectionOrder + 1] = id
    end

    hook.Run("OnBuilderSelectionUpdated", self:GetSelected())
end

--- Replaces the local selection with every member of a named group.
---@param group string Group identifier.
function BUILDER:SelectGroup(group)
    self.selection = {}
    self.selectionOrder = {}

    for i = 1, #self.mirror do
        local record = self.mirror[i]
        if ( record.group == group and record.kind != "zone" ) then
            self.selection[record.id] = true
            self.selectionOrder[#self.selectionOrder + 1] = record.id
        end
    end

    hook.Run("OnBuilderSelectionUpdated", self:GetSelected())
end

--- Clears the local selection and any pending preview.
function BUILDER:ClearSelection()
    self.selection = {}
    self.selectionOrder = {}
    self:ClearPreview()

    hook.Run("OnBuilderSelectionUpdated", {})
end

--- Finds the saved placement nearest a world point.
---@param position Vector Search centre.
---@param range number Search radius.
---@return table|nil record
---@return number distance
function BUILDER:FindNearest(position, range)
    local best
    local distance = range * range

    for i = 1, #self.mirror do
        local record = self.mirror[i]
        if ( isvector(record.pos) ) then
            local candidate = record.pos:DistToSqr(position)

            if ( candidate < distance ) then
                best = record
                distance = candidate
            end
        end
    end

    return best, math.sqrt(distance)
end

--- Receives a complete ordered page sequence without exposing partially received records.
function BUILDER:ReceivePage(page, total, records, metadata, bDelta)
    if ( !isnumber(page) or !isnumber(total) or !istable(records) ) then
        return
    end

    if ( page < 1 or total < page or total > 2048 ) then
        return
    end

    if ( page == 1 ) then
        incoming = {
            nextPage = 1,
            total = total,
            records = {},
            metadata = istable(metadata) and metadata or {},
            bDelta = bDelta == true,
        }
    end

    if ( !incoming or incoming.nextPage != page or incoming.total != total or incoming.bDelta != (bDelta == true) ) then
        return
    end

    for i = 1, #records do
        if ( istable(records[i]) and isstring(records[i].id) ) then
            incoming.records[#incoming.records + 1] = records[i]
        end
    end

    incoming.nextPage = page + 1

    if ( page < total ) then
        return
    end

    if ( incoming.bDelta ) then
        local replacements = {}
        for _, record in ipairs(incoming.records) do
            replacements[record.id] = record
        end

        local merged = {}
        for _, record in ipairs(self.mirror) do
            local replacement = replacements[record.id]
            if ( !replacement or !replacement.removed ) then
                merged[#merged + 1] = replacement or record
            end

            replacements[record.id] = nil
        end

        for _, record in SortedPairs(replacements) do
            if ( !record.removed ) then
                merged[#merged + 1] = record
            end
        end

        self.mirror = merged
    else
        self.mirror = incoming.records
    end

    for key, value in pairs(incoming.metadata) do
        self.metadata[key] = value
    end

    incoming = nil

    for id in pairs(self.selection) do
        if ( !self:GetRecord(id) ) then
            self.selection[id] = nil
            table.RemoveByValue(self.selectionOrder, id)
        end
    end

    hook.Run("OnBuilderSessionUpdated", self.mirror, self.metadata)
end

--- Receives large creative libraries independently from placement paging.
function BUILDER:ReceiveMetadata(page, total, key, values)
    if ( !METADATA_KEYS[key] or !isnumber(page) or !isnumber(total) or !istable(values) ) then
        return
    end

    if ( page < 1 or total < page or total > 2048 ) then
        return
    end

    if ( page == 1 ) then
        incomingMetadata[key] = {
            nextPage = 1,
            total = total,
            values = {},
        }
    end

    local pending = incomingMetadata[key]
    if ( !pending or pending.nextPage != page or pending.total != total ) then
        return
    end

    for i = 1, #values do
        pending.values[#pending.values + 1] = values[i]
    end

    pending.nextPage = page + 1

    if ( page < total ) then
        return
    end

    if ( key == "historyAppend" ) then
        self:AppendHistory(pending.values)
    else
        self.metadata[key] = pending.values
    end

    incomingMetadata[key] = nil

    if ( key == "prefabs" ) then
        incomingPrefabs = {}
    end

    hook.Run("OnBuilderSessionUpdated", self.mirror, self.metadata)
end

--- Adds newly sent edit history to the end of the local list, keeping the hundred most recent entries the server would send in a full sync.
---@param entries table
function BUILDER:AppendHistory(entries)
    local history = self.metadata.history or {}

    for _, entry in ipairs(entries) do
        history[#history + 1] = entry
    end

    while ( #history > 100 ) do
        table.remove(history, 1)
    end

    self.metadata.history = history
end

--- Resolves a shared prefab summary without replacing the library array.
---@param id string
---@return table|nil
function BUILDER:GetPrefab(id)
    for _, prefab in ipairs(self.metadata.prefabs or {}) do
        if ( prefab.id == id ) then
            return prefab
        end
    end
end

--- Receives bounded prefab geometry pages and publishes only complete previews.
---@param id string
---@param page number
---@param total number
---@param records table
function BUILDER:ReceivePrefab(id, page, total, records)
    if ( !isstring(id) or !isnumber(page) or !isnumber(total) or !istable(records) ) then
        return
    end

    if ( page < 1 or total < page or total > 2048 ) then
        return
    end

    local prefab = self:GetPrefab(id)
    if ( !prefab ) then
        return
    end

    if ( page == 1 ) then
        incomingPrefabs[id] = {
            nextPage = 1,
            total = total,
            records = {},
        }
        prefab.records = nil
    end

    local pending = incomingPrefabs[id]
    if ( !pending or pending.nextPage != page or pending.total != total ) then
        return
    end

    for _, record in ipairs(records) do
        if ( istable(record) ) then
            pending.records[#pending.records + 1] = record
        end
    end

    pending.nextPage = page + 1

    if ( page < total ) then
        return
    end

    incomingPrefabs[id] = nil

    if ( isnumber(prefab.count) and #pending.records != prefab.count ) then
        return
    end

    prefab.records = pending.records
    hook.Run("OnBuilderSessionUpdated", self.mirror, self.metadata)
end

--- Applies the server's build state and releases local ghosts when authoring ends.
function BUILDER:ReceiveState(state)
    if ( !istable(state) ) then
        return
    end

    self.state = state

    if ( !state.enabled ) then
        self:ClearSelection()
    end

    hook.Run("OnBuilderStateUpdated", state)
end

--- Displays the result of a completed server action.
function BUILDER:ReceiveResult(bSuccess, message)
    if ( !isstring(message) or message == "" ) then
        return
    end

    message = marauth.language:Translate(message)

    marauth.notifications:Add(message, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
    hook.Run("OnBuilderActionResult", bSuccess, message)
end

--- Acknowledges a completed page so the server cannot flood the reliable channel with its remaining layout.
---@param id? number
---@param index? number
function BUILDER:AcknowledgeSync(id, index)
    if ( isnumber(id) and isnumber(index) ) then
        net.Start("marauth.builder.sync_ack")
            net.WriteUInt(id, 32)
            net.WriteUInt(index, 32)
        net.SendToServer()
    end
end

net.Receive("marauth.builder.sync", function()
    local page = net.ReadUInt(32)
    local total = net.ReadUInt(32)
    local records = net.ReadTable(true)

    local metadata
    if ( net.ReadBool() ) then
        metadata = net.ReadTable()
    end

    local id = net.ReadUInt(32)
    local index = net.ReadUInt(32)

    BUILDER:ReceivePage(page, total, records, metadata)
    BUILDER:AcknowledgeSync(id, index)
end)

net.Receive("marauth.builder.delta", function()
    local page = net.ReadUInt(32)
    local total = net.ReadUInt(32)
    local records = net.ReadTable(true)

    local metadata
    if ( net.ReadBool() ) then
        metadata = net.ReadTable()
    end

    local id = net.ReadUInt(32)
    local index = net.ReadUInt(32)

    BUILDER:ReceivePage(page, total, records, metadata, true)
    BUILDER:AcknowledgeSync(id, index)
end)

net.Receive("marauth.builder.save_status", function()
    local status = net.ReadString()

    if ( isstring(status) ) then
        BUILDER.metadata.saveStatus = status
        hook.Run("OnBuilderSessionUpdated", BUILDER.mirror, BUILDER.metadata)
    end
end)

net.Receive("marauth.builder.metadata", function()
    local page = net.ReadUInt(32)
    local total = net.ReadUInt(32)
    local key = net.ReadString()
    local values = net.ReadTable(true)
    local id = net.ReadUInt(32)
    local index = net.ReadUInt(32)

    BUILDER:ReceiveMetadata(page, total, key, values)
    BUILDER:AcknowledgeSync(id, index)
end)

net.Receive("marauth.builder.prefab", function()
    local prefabID = net.ReadString()
    local page = net.ReadUInt(32)
    local total = net.ReadUInt(32)
    local records = net.ReadTable(true)
    local id = net.ReadUInt(32)
    local index = net.ReadUInt(32)

    BUILDER:ReceivePrefab(prefabID, page, total, records)
    BUILDER:AcknowledgeSync(id, index)
end)

net.Receive("marauth.builder.state", function()
    local state = net.ReadTable()

    local id
    if ( net.ReadBool() ) then
        id = net.ReadUInt(32)
    end

    local index
    if ( net.ReadBool() ) then
        index = net.ReadUInt(32)
    end

    BUILDER:ReceiveState(state)
    BUILDER:AcknowledgeSync(id, index)
end)

net.Receive("marauth.builder.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    BUILDER:ReceiveResult(bSuccess, message)
end)
