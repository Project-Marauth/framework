local BUILDER = marauth.builder
local JOURNAL_VERSION = 2
local FLUSH_SECONDS = 15
local MAX_BATCH_EDITS = 16
local CHECKPOINT_SECONDS = 300
local CHECKPOINT_IDLE_SECONDS = 30
local HISTORY_ARCHIVE_VERSION = 1
local HISTORY_RETAINED = 500
local COLLECTIONS = {
    placements = true,
    constraints = true,
    layers = true,
    groups = true,
    zones = true,
    zoneSettings = true,
    environment = true,
}

BUILDER.pendingEdits = BUILDER.pendingEdits or {}

--- Returns the immutable edit directory belonging to the current layout file.
---@return string
function BUILDER:GetJournalDirectory()
    return self:GetSessionPath() .. ".journal/"
end

--- Returns the directory that holds edit history moved out of the live layout.
---@return string
function BUILDER:GetHistoryArchiveDirectory()
    return self:GetSessionPath() .. ".history/"
end

--- Moves all but the most recent edit history entries out of the live layout into a verified archive file beside it. Every entry carries complete before and after copies of what it changed, so years of edits made the layout file tens of megabytes and kept all of it in server memory, where the garbage collector had to walk it on every cycle. Nothing is removed unless the archive was written and read back intact.
---@return boolean bArchived Whether the live history was shortened.
function BUILDER:ArchiveHistory()
    local history = self.layout.history
    local overflow = #history - HISTORY_RETAINED
    if ( overflow <= 0 ) then
        return false
    end

    local path = self:GetHistoryArchiveDirectory() .. string.format("%012d.json", self.layout.revision or 0)
    local staging = path .. ".pending.json"

    if ( file.Exists(path, "DATA") ) then
        return false
    end

    local archived = {}
    for i = 1, overflow do
        archived[i] = history[i]
    end

    local encoded = {
        version = HISTORY_ARCHIVE_VERSION,
        map = game.GetMap(),
        revision = self.layout.revision or 0,
        archivedAt = os.time(),
        entries = self:EncodeValue(archived),
    }

    if ( !marauth.util:WriteJSON(staging, encoded) or !self:ValuesEqual(encoded, marauth.util:ReadJSON(staging, true)) or !file.Rename(staging, path) ) then
        marauth.util:PrintWarning("[Build Mode] Edit history could not be archived; the full history has been kept.")
        return false
    end

    local retained = {}
    for i = overflow + 1, #history do
        retained[#retained + 1] = history[i]
    end

    self.layout.history = retained
    marauth.util:Print("[Build Mode] Archived " .. overflow .. " older edit history entries to " .. path .. ".")

    return true
end

--- Queues an immutable attributed edit without accessing disk or delaying live changes.
---@param before table
---@param entry table
---@return boolean
function BUILDER:SaveJournal(before, entry)
    self.pendingEdits[#self.pendingEdits + 1] = {
        beforeRevision = before.revision or 0,
        revision = self.layout.revision,
        entry = entry,
    }
    self.nextJournalFlush = self.nextJournalFlush or CurTime() + FLUSH_SECONDS
    self.lastCheckpointTime = self.lastCheckpointTime or os.time()
    self.lastEditTime = os.time()
    self.saveStatus = "@builder.server.save.pending"

    return true
end

--- Publishes persistence feedback without retransmitting the map or creative libraries.
---@param status string
function BUILDER:SetSaveStatus(status)
    local bChanged = self.saveStatus != status
    self.saveStatus = status

    if ( bChanged and self.SyncSaveStatus ) then
        self:SyncSaveStatus()
    end
end

--- Retains all pending edits for retry when a staged batch fails verification or promotion.
---@return boolean
function BUILDER:FailJournalBatch()
    if ( self.journalJob and self.journalJob.bPromoted ) then
        file.Delete(self.journalJob.path)
    end

    self.journalJob = nil
    self.nextJournalFlush = CurTime() + FLUSH_SECONDS
    self:SetSaveStatus("@builder.server.save.failed_retry")
    marauth.util:PrintWarning("[Build Mode] Autosave failed; live edits remain queued for retry.")

    return false
end

--- Performs one bounded batch stage per server tick, encoding at most one edit at a time.
---@return boolean
function BUILDER:ProcessJournalStep()
    local job = self.journalJob
    if ( !job ) then
        local count = math.min(#self.pendingEdits, MAX_BATCH_EDITS)
        if ( count == 0 ) then
            return true
        end

        local first = self.pendingEdits[1]
        local last = self.pendingEdits[count]
        local path = self:GetJournalDirectory() .. string.format("%012d.json", last.revision)
        job = {
            path = path,
            staging = path .. ".pending.json",
            count = count,
            stage = "encode",
            encoded = {
                version = JOURNAL_VERSION,
                map = game.GetMap(),
                beforeRevision = first.beforeRevision,
                revision = last.revision,
                entries = {},
            },
        }
        self.journalJob = job
    end

    if ( job.stage == "encode" ) then
        local index = #job.encoded.entries + 1
        job.encoded.entries[index] = self:EncodeValue(self.pendingEdits[index].entry)

        if ( index == job.count ) then
            job.stage = "write"
        end
    elseif ( job.stage == "write" ) then
        if ( file.Exists(job.path, "DATA") or !marauth.util:WriteJSON(job.staging, job.encoded) ) then
            return self:FailJournalBatch()
        end

        job.stage = "verify"
    elseif ( job.stage == "verify" ) then
        if ( !self:ValuesEqual(job.encoded, marauth.util:ReadJSON(job.staging, true)) ) then
            return self:FailJournalBatch()
        end

        job.stage = "promote"
    elseif ( job.stage == "promote" ) then
        if ( !file.Rename(job.staging, job.path) ) then
            return self:FailJournalBatch()
        end

        job.bPromoted = true
        job.stage = "confirm"
    elseif ( job.stage == "confirm" ) then
        if ( !self:ValuesEqual(job.encoded, marauth.util:ReadJSON(job.path, true)) ) then
            return self:FailJournalBatch()
        end

        for _ = 1, job.count do
            table.remove(self.pendingEdits, 1)
        end

        self.journalJob = nil
        self.savedRevision = job.encoded.revision
        self.nextJournalFlush = #self.pendingEdits > 0 and CurTime() or nil
        self:SetSaveStatus(#self.pendingEdits > 0 and "@builder.server.save.pending" or "@builder.server.save.saved")
    end

    return true
end

--- Flushes queued edits for explicit checkpoints or graceful shutdown without sampling live entities.
---@return boolean
function BUILDER:FlushJournal()
    while ( #self.pendingEdits > 0 ) do
        if ( !self:ProcessJournalStep() ) then
            return false
        end
    end

    return true
end

--- Allows automatic full-layout work only while no human players are connected.
---@return boolean
function BUILDER:CanCheckpoint()
    for _, client in player.Iterator() do
        if ( !client:IsBot() ) then
            return false
        end
    end

    return true
end

--- Advances periodic autosaves and compacts quiet journals only on an empty server.
function BUILDER:CheckPersistence()
    if ( !self.layout or self.readOnly ) then
        return
    end

    if ( self.journalJob or #self.pendingEdits > 0 and CurTime() >= (self.nextJournalFlush or 0) ) then
        self:ProcessJournalStep()
        return
    end

    local now = os.time()
    if ( #self.pendingEdits == 0 and (self.layout.revision or 0) != (self.checkpointRevision or 0) and now - (self.lastCheckpointTime or now) >= CHECKPOINT_SECONDS and now - (self.lastEditTime or now) >= CHECKPOINT_IDLE_SECONDS and self:CanCheckpoint() ) then
        self.lastCheckpointTime = now

        if ( !self:Save() ) then
            self:SetSaveStatus("@builder.server.save.checkpoint_failed")
            marauth.util:PrintWarning("[Build Mode] Checkpoint failed; verified edit batches have been preserved.")
        end
    end
end

--- Replays contiguous verified edits into a private candidate without overwriting damaged files.
---@param baseline table
---@return table|nil
---@return string|nil
function BUILDER:RecoverJournal(baseline)
    local directory = self:GetJournalDirectory()
    local names = file.Find(directory .. "*.json", "DATA") or {}
    table.sort(names)
    local candidate = table.Copy(baseline)
    candidate.history = candidate.history or {}

    for _, name in ipairs(names) do
        local number = string.match(name, "^(%d+)%.json$")
        if ( !number ) then
            continue
        end

        local revision = tonumber(number)
        if ( revision <= (candidate.revision or 0) ) then
            continue
        end

        local raw = marauth.util:ReadJSON(directory .. name, true)
        local journal = raw and self:DecodeValue(raw)
        if ( !istable(journal) or (journal.version != 1 and journal.version != JOURNAL_VERSION) or journal.map != game.GetMap() or journal.revision != revision or !isnumber(journal.beforeRevision) ) then
            return nil, "An edit record is invalid or missing. Original layout and edits have been preserved."
        end

        local entries = journal.version == 1 and { journal.entry } or journal.entries
        if ( !istable(entries) or #entries == 0 or journal.beforeRevision + #entries != revision ) then
            return nil, "An edit batch is invalid. Original layout and edits have been preserved."
        end

        for index, entry in ipairs(entries) do
            local entryRevision = journal.beforeRevision + index
            if ( entryRevision <= (candidate.revision or 0) ) then
                continue
            end

            if ( entryRevision != (candidate.revision or 0) + 1 or !istable(entry) or !isstring(entry.id) or !isstring(entry.actor) or !isstring(entry.name) or !isstring(entry.label) or !isnumber(entry.time) or !istable(entry.patch) or #entry.patch == 0 ) then
                return nil, "An edit record is invalid or missing. Original layout and edits have been preserved."
            end

            for _, change in ipairs(entry.patch) do
                if ( !istable(change) or !COLLECTIONS[change.collection] or !(isstring(change.id) or isnumber(change.id)) or !(istable(change.before) or change.before == false) or !(istable(change.after) or change.after == false) ) then
                    return nil, "An edit record contains an invalid change."
                end

                candidate[change.collection] = candidate[change.collection] or {}
                local current = candidate[change.collection][change.id]
                if ( !self:ValuesEqual(current or false, change.before) ) then
                    return nil, "An edit record conflicts with the saved layout."
                end

                candidate[change.collection][change.id] = change.after != false and table.Copy(change.after) or nil
            end

            candidate.history[#candidate.history + 1] = entry
            candidate.revision = entryRevision
        end
    end

    if ( !self:ValidateLayout(candidate) ) then
        return nil, "Recovered edits do not form a valid layout."
    end

    return candidate
end

--- Removes only edits already covered by the retained previous checkpoint.
---@param revision number
function BUILDER:PruneJournal(revision)
    local directory = self:GetJournalDirectory()
    for _, name in ipairs(file.Find(directory .. "*.json", "DATA") or {}) do
        local number = string.match(name, "^(%d+)%.json$")
        if ( number and tonumber(number) <= revision ) then
            file.Delete(directory .. name)
        end
    end
end
