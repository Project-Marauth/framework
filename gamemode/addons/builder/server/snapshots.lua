local BUILDER = marauth.builder
local DAILY_CHECK_SECONDS = 60
local SNAPSHOT_IDLE_SECONDS = 30

--- Records lightweight snapshot summaries so browsing the library does not parse every saved map.
---@param name string
---@param snapshot table
function BUILDER:IndexSnapshot(name, snapshot)
    self.snapshotIndex = self.snapshotIndex or {}
    local path = self:GetSnapshotPath(name)
    local filename = string.GetFileFromFilename(path)
    self.snapshotIndex[filename] = {
        name = name,
        time = file.Time(path, "DATA"),
        count = table.Count(snapshot.placements or {}),
    }

    if ( !marauth.util:WriteJSON(self:GetMapDirectory() .. "build_snapshot_index.json", self.snapshotIndex) ) then
        marauth.util:PrintWarning("[Build Mode] Snapshot saved, but its library index could not be written.")
    end
end

--- Creates at most one UTC-day snapshot on an empty, quiet server, retaining journaled edits on failure.
function BUILDER:CheckDailySnapshot()
    local now = os.time()
    if ( !self.layout or self.readOnly or now < (self.nextDailyCheck or 0) ) then
        return
    end

    self.nextDailyCheck = now + DAILY_CHECK_SECONDS
    local revision = self.layout.revision or 0
    local day = os.date("!%Y-%m-%d", now)
    if ( revision == (self.layout.dailySnapshotRevision or 0) or self.layout.dailySnapshotDay == day or now - (self.lastEditTime or 0) < SNAPSHOT_IDLE_SECONDS ) then
        return
    end

    if ( !self:CanCheckpoint() ) then
        return
    end

    local name = "daily_" .. day
    local path = self:GetSnapshotPath(name)
    local snapshot = marauth.util:ReadJSON(path, true)
    if ( !snapshot ) then
        local encoded = self:EncodeValue(self.layout)
        local staging = path .. ".pending.json"
        if ( !marauth.util:WriteJSON(staging, encoded) or !self:ValuesEqual(encoded, marauth.util:ReadJSON(staging, true)) ) then
            marauth.util:PrintWarning("[Build Mode] Daily snapshot failed verification; original layout preserved.")
            return
        end

        if ( file.Exists(path, "DATA") ) then
            marauth.util:PrintWarning("[Build Mode] Existing daily snapshot is unreadable; original file preserved.")
            return
        end

        file.Rename(staging, path)
        snapshot = marauth.util:ReadJSON(path, true)
        if ( !snapshot or !self:ValuesEqual(encoded, snapshot) ) then
            marauth.util:PrintWarning("[Build Mode] Daily snapshot promotion failed; original layout preserved.")
            return
        end
    end

    if ( !self:ValidateLayout(self:DecodeValue(snapshot)) ) then
        marauth.util:PrintWarning("[Build Mode] Daily snapshot is invalid; original file preserved.")
        return
    end

    local previousDay = self.layout.dailySnapshotDay
    local previousRevision = self.layout.dailySnapshotRevision
    self.layout.dailySnapshotDay = day
    self.layout.dailySnapshotRevision = snapshot.revision or 0
    if ( !self:Save() ) then
        self.layout.dailySnapshotDay = previousDay
        self.layout.dailySnapshotRevision = previousRevision
        marauth.util:PrintWarning("[Build Mode] Daily snapshot saved, but its checkpoint failed; edit records retained.")
        return
    end

    self:IndexSnapshot(name, snapshot)
    self:SyncAll()
end
