--- Platform-owned access grants, kept separate from staff entries so whitelist revocation cannot erase an independent pass or deny.
---@realm server

local access = marauth.admin.access
local SNAPSHOT_PATH = marauth.util:BuildDataPath("admin_playtesters", { scope = "project" })
local MAX_PLAYTESTERS = 10000

access.playtesters = access.playtesters or {}

--- Whether the latest accepted platform whitelist grants this account access independently of staff entries.
---@realm server
---@param steamID64 string
---@return boolean bPlaytester
function access:IsPlaytester(steamID64)
    return self.playtesters[steamID64] != nil
end

--- Validates a complete platform snapshot before building its managed allow entries.
---@realm server
---@param entries table Array of SteamID64 and display-name records.
---@param bStored? boolean Restore timestamps from the persisted snapshot.
---@return table|nil roster SteamID64-keyed managed entries, or nil for an invalid snapshot.
function access:BuildPlaytesterRoster(entries, bStored)
    if ( !istable(entries) or #entries > MAX_PLAYTESTERS ) then return nil end

    local count = #entries
    for key in pairs(entries) do
        if ( !isnumber(key) or key < 1 or key > count or key != math.floor(key) ) then return nil end
    end

    local roster = {}
    for i = 1, count do
        local row = entries[i]
        if ( !istable(row) or !self:IsSteamID64(row.steamID64) ) then return nil end
        if ( row.name != nil and !isstring(row.name) ) then return nil end
        if ( roster[row.steamID64] ) then return nil end

        local existing = self.playtesters[row.steamID64]
        local addedAt = existing and existing.addedAt or os.time()
        if ( bStored and isnumber(row.addedAt) and row.addedAt > 0 and row.addedAt <= os.time() ) then
            addedAt = math.floor(row.addedAt)
        end

        local name = string.gsub(row.name or "", "%s+", " ")

        roster[row.steamID64] = {
            id = 0,
            steamID64 = row.steamID64,
            type = MARAUTH_ACCESS_TYPE_ALLOW,
            name = string.sub(string.Trim(name), 1, MARAUTH_ACCESS_NAME_MAX),
            reason = "Playtester whitelist (managed by Resilience)",
            addedBy = "PLATFORM",
            addedAt = addedAt,
            expires = 0,
            data = {
                source = "resilience_playtesters",
                addedByName = "Resilience platform",
            },
        }
    end

    return roster
end

--- Replaces only the platform-owned grants, regardless of whether the server is open or closed; failed validation or persistence leaves the last accepted snapshot intact.
---@realm server
---@param entries table Complete playtester whitelist, including offline accounts; an empty array revokes all platform grants.
---@return boolean bSuccess
---@return string|nil reason
function access:SyncPlaytesters(entries)
    local roster = self:BuildPlaytesterRoster(entries)
    if ( !roster ) then return false, "Invalid playtester snapshot." end

    local bChanged = false
    for steamID64, entry in pairs(roster) do
        local existing = self.playtesters[steamID64]
        if ( !existing or existing.name != entry.name ) then
            bChanged = true
            break
        end
    end

    for steamID64 in pairs(self.playtesters) do
        if ( !roster[steamID64] ) then
            bChanged = true
            break
        end
    end

    if ( !bChanged ) then return true end

    local stored = {}
    for _, entry in pairs(roster) do
        stored[#stored + 1] = {
            steamID64 = entry.steamID64,
            name = entry.name,
            addedAt = entry.addedAt,
        }
    end

    if ( !marauth.util:WriteJSON(SNAPSHOT_PATH, stored) ) then
        return false, "Could not persist playtester access."
    end

    self.playtesters = roster
    self:Broadcast()

    if ( self.bReady ) then
        self:EnforceOnline()
    end

    return true
end

--- Restores the last accepted whitelist before the relay connects; the normal database-ready gate still protects manual denies during startup.
---@realm server
function access:LoadPlaytesters()
    local stored = marauth.util:ReadJSON(SNAPSHOT_PATH, true)
    if ( !stored ) then return end

    local roster = self:BuildPlaytesterRoster(stored, true)
    if ( !roster ) then
        marauth.util:PrintWarning("[access] ignored an invalid cached playtester whitelist.")
        return
    end

    self.playtesters = roster
end

access:LoadPlaytesters()
