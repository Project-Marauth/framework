--- Client mirror of the access roster, replaced atomically once every chunk of the latest server snapshot arrives.
---@realm client

local access = marauth.admin.access
local SYNC_CHUNK_SIZE = 32
local SYNC_MAX_CHUNKS = 4096
local SYNC_TIMEOUT = 30
local SYNC_TIMER = "marauth.admin.access.sync_timeout"

access.stored = access.stored or {}
access.bEnforce = access.bEnforce or false
access.bReady = access.bReady or false
access.syncSnapshotID = access.syncSnapshotID or 0

-- steamID64 -> one of that account's entries. The roster arrives as a sorted array, and the Steam name resolver needs to ask what name is stored against an id without walking it.
access.byID = access.byID or {}

--- Asks the server for the current roster. Called when the section opens; a caller without access simply gets no reply.
---@realm client
function access:RequestAll()
    net.Start("marauth.access.request")
    net.SendToServer()
end

--- Counts the mirror by state, for the readout under the enforcement line. An expired row is counted as expired whichever kind it is, matching what the filter chips offer.
---@realm client
---@return table counts { total, allow, deny, expired }.
function access:GetCounts()
    local counts = { total = #self.stored, allow = 0, deny = 0, expired = 0 }

    for i = 1, #self.stored do
        local entry = self.stored[i]

        if ( !self:IsEntryActive(entry) ) then
            counts.expired = counts.expired + 1
            continue
        end

        if ( entry.type == MARAUTH_ACCESS_TYPE_DENY ) then
            counts.deny = counts.deny + 1
            continue
        end

        counts.allow = counts.allow + 1
    end

    return counts
end

--- Discards an incomplete snapshot without changing the visible roster, then requests a fresh one.
---@realm client
function access:ExpireRosterSync()
    self.syncPending = nil
    self:RequestAll()
end

--- Reassembles the newest snapshot in order and publishes its roster and gate state together; duplicate and superseded chunks never replace current state.
---@realm client
---@param payload table A bounded chunk of one roster snapshot.
function access:ReceiveRosterChunk(payload)
    if ( !istable(payload) or !istable(payload.roster) or #payload.roster > SYNC_CHUNK_SIZE ) then return end

    local snapshotID = payload.snapshotID
    local index = payload.chunkIndex
    local count = payload.chunkCount
    if ( !isnumber(snapshotID) or snapshotID <= 0 or snapshotID != math.floor(snapshotID) or snapshotID == math.huge ) then return end
    if ( !isnumber(count) or count < 1 or count > SYNC_MAX_CHUNKS or count != math.floor(count) ) then return end
    if ( !isnumber(index) or index < 1 or index > count or index != math.floor(index) ) then return end
    if ( snapshotID < self.syncSnapshotID ) then return end

    if ( snapshotID > self.syncSnapshotID ) then
        self.syncSnapshotID = snapshotID
        self.syncPending = {
            chunks = {},
            count = count,
            received = 0,
            bEnforce = payload.bEnforce == true,
            bReady = payload.bReady == true,
        }
    end

    local pending = self.syncPending
    if ( !pending or pending.count != count or pending.chunks[index] ) then return end
    if ( pending.bEnforce != ( payload.bEnforce == true ) or pending.bReady != ( payload.bReady == true ) ) then return end

    for i = 1, #payload.roster do
        local entry = payload.roster[i]
        if ( !istable(entry) or !isstring(entry.steamID64) ) then return end
    end

    pending.chunks[index] = payload.roster
    pending.received = pending.received + 1

    timer.Create(SYNC_TIMER, SYNC_TIMEOUT, 1, function()
        access:ExpireRosterSync()
    end)

    if ( pending.received < pending.count ) then return end

    local roster = {}
    local byID = {}

    for i = 1, pending.count do
        local entries = pending.chunks[i]
        for j = 1, #entries do
            local entry = entries[j]
            roster[#roster + 1] = entry
            byID[entry.steamID64] = entry
        end
    end

    self.stored = roster
    self.byID = byID
    self.bEnforce = pending.bEnforce
    self.bReady = pending.bReady
    self.syncPending = nil
    timer.Remove(SYNC_TIMER)

    hook.Run("OnAccessUpdated")
end

net.Receive("marauth.access.sync", function()
    local payload = net.ReadTable()

    access:ReceiveRosterChunk(payload)
end)

net.Receive("marauth.access.result", function()
    local bSuccess = net.ReadBool()
    local message = net.ReadString()

    local count
    if ( net.ReadBool() ) then
        count = net.ReadUInt(32)
    end

    local arg = net.ReadType()

    if ( !isstring(message) or message == "" ) then return end

    local text = isnumber(count) and marauth.language:GetPlural(message, count, arg) or marauth.language:Translate(message)

    marauth.notifications:Add(text, 6, bSuccess and MARAUTH_TYPE_SUCCESS or MARAUTH_TYPE_ERROR)
end)
