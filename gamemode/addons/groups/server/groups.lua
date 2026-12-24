--- Server-authoritative persistence and mutation for groups. The server owns every record, validates and applies each change, persists it, and pushes updates to members. Net handlers (see `server/net.lua`) call into these methods after gating the request; the methods themselves assume the action is already authorized and focus on state + persistence + replication.
---@realm server

-- Pending invites, authoritative store: groupID -> charID -> record. Group-keyed so `Serialize` can carry a group's pending list without scanning every character. Initialised here (this file loads before the net + hook files) so cleanup never touches a nil table. Records are RAM-only: they never persist and die with the round.
marauth.groups.invites = marauth.groups.invites or {}

-- Derived reverse index: charID -> groupID -> true. Keeps accept / decline an O(1) lookup. Both tables are only ever mutated through the invite helpers below.
marauth.groups.inviteIndex = marauth.groups.inviteIndex or {}

-- ---------------------------------------------------------------------------
-- Table registration + hydration
-- ---------------------------------------------------------------------------

marauth.database.tables.groups = marauth.database.tables.groups or {
    key = "groups",
    primaryKey = "id",
    columns = {
        {"id",           "INT NOT NULL AUTO_INCREMENT"},
        {"name",         "VARCHAR(64)"},
        {"alignment",    "VARCHAR(64)"},
        {"leaderCharID", "INT NOT NULL DEFAULT 0"},
        {"invID",        "INT NOT NULL DEFAULT 0"},
        {"createTime",   "INT UNSIGNED"},
        -- JSON blob: color {r,g,b}, emblem id, ranks, announcements, storageRecordID.
        {"data",         "TEXT"},
    },
}

marauth.database.tables.group_members = marauth.database.tables.group_members or {
    key = "group_members",
    primaryKey = "id",
    columns = {
        {"id",       "INT NOT NULL AUTO_INCREMENT"},
        {"groupID",  "INT NOT NULL DEFAULT 0"},
        {"charID",   "INT NOT NULL DEFAULT 0"},
        {"rankID",   "VARCHAR(32)"},
        {"joinTime", "INT UNSIGNED"},
        -- JSON blob: cached character name for offline roster display.
        {"data",     "TEXT"},
    },
}

--- Resolves a character's current name for roster caching, falling back to a placeholder when the character isn't loaded.
---@realm server
---@param charID number Character id.
---@return string
local function resolveCharacterName(charID)
    local character = marauth.character.stored[tonumber(charID) or 0]
    if ( istable(character) and isstring(character.name) ) then return character.name end

    return "Character #" .. tostring(charID)
end

--- Encodes the group's variable identity / rank / announcement state into the `data` column JSON.
---@realm server
---@param group table Group record.
---@return string
local function encodeGroupData(group)
    local color = group:GetColor()
    return marauth.util:EncodeJSON({
        color           = { color.r, color.g, color.b },
        emblem          = group:GetEmblemID(),
        ranks           = group.ranks,
        leaderRankName  = group.leaderRankName,
        announcements   = group.announcements,
        storageRecordID = tonumber(group.storageRecordID) or 0,
    })
end

--- Hydrates the in-memory registry from the DB: one pass over the groups table, then one pass over the members table to attach rosters. Fires `OnGroupsLoaded` when done.
---@realm server
---@param callback? function function(success, count)
function marauth.groups:LoadAll(callback)
    local query = marauth.mysql:Select(marauth.database:Table("groups"))
    query:Callback(function(result, status)
        if ( status == false or !istable(result) ) then
            marauth.util:PrintWarning("[Groups] LoadAll: groups select failed")
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        local count = 0
        for i = 1, #result do
            local row = result[i]
            if ( !istable(row) ) then continue end

            local id = tonumber(row.id) or 0
            if ( id < 1 ) then continue end

            local data = marauth.util:DecodeJSON(row.data, {})
            local color = istable(data.color) and Color(data.color[1] or 255, data.color[2] or 255, data.color[3] or 255) or MARAUTH_COLOR_WHITE

            self:Register({
                id              = id,
                name            = tostring(row.name or "Unnamed Group"),
                alignment       = tostring(row.alignment or ""),
                leaderCharID    = tonumber(row.leaderCharID) or 0,
                invID           = tonumber(row.invID) or 0,
                createTime      = tonumber(row.createTime) or 0,
                color           = color,
                emblem          = isstring(data.emblem) and data.emblem or "",
                ranks           = istable(data.ranks) and data.ranks or self:DefaultRanks(),
                leaderRankName  = isstring(data.leaderRankName) and data.leaderRankName or nil,
                announcements   = istable(data.announcements) and data.announcements or {},
                storageRecordID = tonumber(data.storageRecordID) or 0,
            })
            count = count + 1
        end

        self:LoadMembers(function()
            marauth.util:PrintSuccess(string.format("[Groups] hydrated %d group(s)", count))
            hook.Run("OnGroupsLoaded")
            if ( isfunction(callback) ) then callback(true, count) end
        end)
    end)

    query:Execute()
end

--- Loads every member row and attaches it to its group in memory.
---@realm server
---@param callback? function function(success)
function marauth.groups:LoadMembers(callback)
    local query = marauth.mysql:Select(marauth.database:Table("group_members"))
    query:Callback(function(result, status)
        if ( status == false or !istable(result) ) then
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        for i = 1, #result do
            local row = result[i]
            if ( !istable(row) ) then continue end

            local group = self:Get(tonumber(row.groupID))
            local charID = tonumber(row.charID)
            if ( !istable(group) or !charID ) then continue end

            local data = marauth.util:DecodeJSON(row.data, {})
            group.members[charID] = {
                charID   = charID,
                rankID   = tostring(row.rankID or ""),
                joinTime = tonumber(row.joinTime) or 0,
                name     = isstring(data.name) and data.name or resolveCharacterName(charID),
            }
        end

        if ( isfunction(callback) ) then callback(true) end
    end)

    query:Execute()
end

-- ---------------------------------------------------------------------------
-- Pending invites
-- ---------------------------------------------------------------------------

--- Records a pending invite for a character. Writes both the authoritative store and the reverse index.
---@realm server
---@param group table Group record.
---@param charID number Invited character id.
---@param record table Invite record: { name, steamID64, inviterCharID, inviterName }.
---@return boolean bAdded False when an invite for that character is already pending.
function marauth.groups:AddInvite(group, charID, record)
    charID = tonumber(charID)
    if ( !charID or !istable(record) ) then return false end

    local groupID = group:GetID()
    if ( self:GetInvite(groupID, charID) ) then return false end

    record.charID = charID
    record.time = os.time()

    self.invites[groupID] = self.invites[groupID] or {}
    self.invites[groupID][charID] = record

    self.inviteIndex[charID] = self.inviteIndex[charID] or {}
    self.inviteIndex[charID][groupID] = true

    return true
end

--- Returns the pending invite record for a character in a group, or nil.
---@realm server
---@param groupID number
---@param charID number
---@return table|nil
function marauth.groups:GetInvite(groupID, charID)
    local pending = self.invites[tonumber(groupID) or 0]
    return istable(pending) and pending[tonumber(charID) or 0] or nil
end

--- Returns a group's pending invites as a charID-keyed map (never nil).
---@realm server
---@param groupID number
---@return table
function marauth.groups:GetInvites(groupID)
    return self.invites[tonumber(groupID) or 0] or {}
end

--- Clears one pending invite, pruning emptied sub-tables.
---@realm server
---@param groupID number
---@param charID number
---@return boolean bCleared False when nothing was pending.
function marauth.groups:ClearInvite(groupID, charID)
    groupID = tonumber(groupID)
    charID = tonumber(charID)
    if ( !groupID or !charID ) then return false end

    local pending = self.invites[groupID]
    if ( !istable(pending) or !pending[charID] ) then return false end

    pending[charID] = nil

    if ( table.IsEmpty(pending) ) then
        self.invites[groupID] = nil
    end

    local index = self.inviteIndex[charID]
    if ( istable(index) ) then
        index[groupID] = nil

        if ( table.IsEmpty(index) ) then
            self.inviteIndex[charID] = nil
        end
    end

    return true
end

--- Clears every invite addressed to a character. Callers sync the returned groups so members see the pending row go.
---@realm server
---@param charID number
---@return table groupIDs Array of affected group ids.
function marauth.groups:ClearInvitesForCharacter(charID)
    charID = tonumber(charID)
    if ( !charID ) then return {} end

    local index = self.inviteIndex[charID]
    if ( !istable(index) ) then return {} end

    local affected = {}
    for groupID, _ in pairs(index) do
        affected[#affected + 1] = groupID
    end

    for i = 1, #affected do
        self:ClearInvite(affected[i], charID)
    end

    return affected
end

--- Clears every invite a group has outstanding (used when it disbands).
---@realm server
---@param groupID number
---@return table charIDs Array of invited character ids.
function marauth.groups:ClearInvitesForGroup(groupID)
    groupID = tonumber(groupID)
    if ( !groupID ) then return {} end

    local pending = self.invites[groupID]
    if ( !istable(pending) ) then return {} end

    local affected = {}
    for charID, _ in pairs(pending) do
        affected[#affected + 1] = charID
    end

    for i = 1, #affected do
        self:ClearInvite(groupID, affected[i])
    end

    return affected
end

--- Syncs each group in a list of ids so members see a cleared pending row immediately. Pairs with the `ClearInvites*` helpers, which return exactly this list.
---@realm server
---@param groupIDs table Array of group ids.
function marauth.groups:SyncInviteCleanup(groupIDs)
    if ( !istable(groupIDs) ) then return end

    for i = 1, #groupIDs do
        local group = self:Get(groupIDs[i])
        if ( istable(group) ) then
            self:Sync(group)
        end
    end
end

--- Drops a group's invites that have expired or whose target went offline, so a pending list never shows a ghost. Invites only resolve for online characters, so an offline target's record is already dead.
---@realm server
---@param group table Group record.
---@return boolean bChanged
function marauth.groups:PruneInvites(group)
    local groupID = group:GetID()
    local pending = self.invites[groupID]
    if ( !istable(pending) ) then return false end

    local expire = tonumber(MARAUTH_CONFIG_GROUP_INVITE_EXPIRE) or 0
    local now = os.time()
    local stale = {}

    for charID, record in pairs(pending) do
        local bExpired = expire > 0 and ( now - (tonumber(record.time) or 0) ) >= expire
        if ( bExpired or !IsValid(self:GetOnlineCharacterPlayer(charID)) ) then
            stale[#stale + 1] = charID
        end
    end

    for i = 1, #stale do
        self:ClearInvite(groupID, stale[i])
    end

    return #stale > 0
end

-- ---------------------------------------------------------------------------
-- Serialization for networking
-- ---------------------------------------------------------------------------

--- Builds the full-detail payload sent to a group's members (everything needed to render the manage UI).
---@realm server
---@param group table Group record.
---@return table
function marauth.groups:Serialize(group)
    local color = group:GetColor()

    self:PruneInvites(group)

    local members = {}
    for charID, member in pairs(group.members) do
        local client = self:GetOnlineCharacterPlayer(charID)

        members[#members + 1] = {
            charID    = charID,
            rankID    = member.rankID,
            name      = member.name,
            joinTime  = member.joinTime,
            steamID64 = IsValid(client) and client:SteamID64() or nil,
        }
    end

    local invites = {}
    for charID, record in pairs(self:GetInvites(group:GetID())) do
        invites[#invites + 1] = {
            charID      = charID,
            name        = record.name,
            steamID64   = record.steamID64,
            inviterName = record.inviterName,
            time        = record.time,
        }
    end

    return {
        id            = group:GetID(),
        name          = group:GetName(),
        color         = { color.r, color.g, color.b },
        emblem        = group:GetEmblemID(),
        alignment     = group:GetAlignmentID(),
        leaderCharID  = group:GetLeaderCharID(),
        invID         = group:GetInvID(),
        createTime    = tonumber(group.createTime) or 0,
        ranks         = group.ranks,
        leaderRankName = group.leaderRankName,
        announcements = group.announcements,
        members       = members,
        invites       = invites,
    }
end

-- ---------------------------------------------------------------------------
-- Replication helpers
-- ---------------------------------------------------------------------------

--- Returns the list of online players who are members of a group.
---@realm server
---@param group table Group record.
---@return table players Array of Player.
function marauth.groups:GetOnlineMembers(group)
    local out = {}
    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( !istable(character) ) then continue end

        if ( group:IsMember(character:GetID()) ) then
            out[#out + 1] = client
        end
    end

    return out
end

--- Pushes the full group detail to one player (or every online member when no target is given) and refreshes each recipient's replicated identity tag.
---@realm server
---@param group table Group record.
---@param target? Player Optional single recipient; defaults to all online members.
function marauth.groups:Sync(group, target)
    local payload = self:Serialize(group)

    if ( IsValid(target) ) then
        net.Start("marauth.groups.detail")
            net.WriteTable(payload)
        net.Send(target)

        self:RefreshTag(target)
        return
    end

    local members = self:GetOnlineMembers(group)
    if ( #members > 0 ) then
        net.Start("marauth.groups.detail")
            net.WriteTable(payload)
        net.Send(members)
    end

    for i = 1, #members do
        self:RefreshTag(members[i])
    end
end

--- Recomputes and replicates a player's lightweight active-group tag (the cheap cross-system identity). Reads the character's persisted active-group selection, falling back to the first group it belongs to, and clears the tag when the character is in no group.
---@realm server
---@param client Player Online player.
function marauth.groups:RefreshTag(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local charID = character:GetID()
    local group = self:ResolveActiveGroup(character)

    if ( !istable(group) ) then
        client:SetSyncVar("groupTag", false)
        return
    end

    client:SetSyncVar("groupTag", group:BuildTag(charID))
end

--- Returns the group a character is currently displaying: the persisted active selection when still valid, otherwise the first group it belongs to (and nil when it belongs to none). Repairs a stale selection.
---@realm server
---@param character table Character.
---@return table|nil
function marauth.groups:ResolveActiveGroup(character)
    local charID = character:GetID()
    local activeID = tonumber(character:GetStoredSyncVar("groupActiveID", 0)) or 0

    local active = self:Get(activeID)
    if ( istable(active) and active:IsMember(charID) ) then return active end

    local owned = self:GetByCharID(charID)
    local fallback = owned[1]
    if ( istable(fallback) ) then
        character:SetStoredSyncVar("groupActiveID", fallback:GetID())
        return fallback
    end

    if ( activeID != 0 ) then
        character:SetStoredSyncVar("groupActiveID", 0)
    end

    return nil
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

--- Creates a group founded by a character. Inserts the group row, allocates shared storage, seeds the default ranks, and inserts the founder as the leader. The caller is responsible for any cost. On success the callback receives the registered group.
---@realm server
---@param opts table { name, alignment, emblem, color (Color), leaderCharID, leaderName }.
---@param callback? function function(success, group)
function marauth.groups:Create(opts, callback)
    local leaderCharID = tonumber(opts.leaderCharID) or 0
    if ( leaderCharID < 1 ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local createTime = os.time()
    local color = IsColor(opts.color) and opts.color or MARAUTH_COLOR_WHITE

    local group = self:Register({
        id            = 0,
        name          = opts.name,
        alignment     = opts.alignment,
        leaderCharID  = leaderCharID,
        invID         = 0,
        createTime    = createTime,
        color         = color,
        emblem        = opts.emblem,
        ranks         = self:DefaultRanks(),
        announcements = {},
    })

    local query = marauth.mysql:Insert(marauth.database:Table("groups"))
    query:Insert("name",         group:GetName())
    query:Insert("alignment",    group:GetAlignmentID())
    query:Insert("leaderCharID", leaderCharID)
    query:Insert("invID",        0)
    query:Insert("createTime",   createTime)
    query:Insert("data",         encodeGroupData(group))

    query:Callback(function(result, status, lastInsertID)
        local id = tonumber(lastInsertID)
        if ( status == false or !id or id < 1 ) then
            marauth.util:PrintError("[Groups] Create: insert failed: " .. tostring(result))
            if ( isfunction(callback) ) then callback(false) end
            return
        end

        group.id = id
        self.stored[id] = group

        group.members[leaderCharID] = {
            charID   = leaderCharID,
            rankID   = "leader",
            joinTime = createTime,
            name     = opts.leaderName or resolveCharacterName(leaderCharID),
        }
        self:InsertMemberRow(group, leaderCharID)

        self:EnsureStorage(group, function()
            self:Save(group)
            hook.Run("OnGroupCreated", group)
            if ( isfunction(callback) ) then callback(true, group) end
        end)
    end)

    query:Execute()
end

--- Persists a group's columns + data blob.
---@realm server
---@param group table Group record.
---@param callback? function function(success)
function marauth.groups:Save(group, callback)
    if ( !istable(group) or group:GetID() < 1 ) then
        if ( isfunction(callback) ) then callback(false) end
        return
    end

    local query = marauth.mysql:Update(marauth.database:Table("groups"))
    query:Update("name",         group:GetName())
    query:Update("alignment",    group:GetAlignmentID())
    query:Update("leaderCharID", group:GetLeaderCharID())
    query:Update("invID",        group:GetInvID())
    query:Update("data",         encodeGroupData(group))
    query:Where("id", group:GetID())

    query:Callback(function(_, status)
        if ( isfunction(callback) ) then callback(status != false) end
    end)

    query:Execute()
end

--- Inserts a member row for a character. In-memory state must already be set.
---@realm server
---@param group table Group record.
---@param charID number Character id.
function marauth.groups:InsertMemberRow(group, charID)
    local member = group:GetMember(charID)
    if ( !istable(member) ) then return end

    local query = marauth.mysql:Insert(marauth.database:Table("group_members"))
    query:Insert("groupID",  group:GetID())
    query:Insert("charID",   charID)
    query:Insert("rankID",   member.rankID)
    query:Insert("joinTime", member.joinTime)
    query:Insert("data",     marauth.util:EncodeJSON({ name = member.name }))
    query:Execute()
end

--- Adds a character as a member at a rank, persists the row, grows storage, and syncs.
---@realm server
---@param group table Group record.
---@param charID number Character id.
---@param rankID string Rank id to assign.
---@return boolean
function marauth.groups:AddMember(group, charID, rankID)
    charID = tonumber(charID)
    if ( !charID or group:IsMember(charID) ) then return false end

    group.members[charID] = {
        charID   = charID,
        rankID   = rankID,
        joinTime = os.time(),
        name     = resolveCharacterName(charID),
    }

    self:InsertMemberRow(group, charID)
    self:ResizeStorage(group)
    hook.Run("OnGroupMemberAdded", group, charID)

    return true
end

--- Removes a member, deletes the row, shrinks storage, syncs, and refreshes the (now ex-)member's tag if they are online.
---@realm server
---@param group table Group record.
---@param charID number Character id.
---@return boolean
function marauth.groups:RemoveMember(group, charID)
    charID = tonumber(charID)
    if ( !charID or !group:IsMember(charID) ) then return false end

    group.members[charID] = nil

    local query = marauth.mysql:Delete(marauth.database:Table("group_members"))
    query:Where("groupID", group:GetID())
    query:Where("charID", charID)
    query:Execute()

    self:ResizeStorage(group)
    hook.Run("OnGroupMemberRemoved", group, charID)

    local client = marauth.groups:GetOnlineCharacterPlayer(charID)
    if ( IsValid(client) ) then
        net.Start("marauth.groups.left")
            net.WriteUInt(group:GetID(), 32)
        net.Send(client)

        self:RefreshTag(client)
    end

    return true
end

--- Sets a member's rank and persists it.
---@realm server
---@param group table Group record.
---@param charID number Character id.
---@param rankID string Rank id.
---@return boolean
function marauth.groups:SetMemberRank(group, charID, rankID)
    local member = group:GetMember(charID)
    if ( !istable(member) ) then return false end

    member.rankID = rankID

    local query = marauth.mysql:Update(marauth.database:Table("group_members"))
    query:Update("rankID", rankID)
    query:Where("groupID", group:GetID())
    query:Where("charID", tonumber(charID))
    query:Execute()

    hook.Run("OnGroupMemberRankChanged", group, charID, rankID)

    return true
end

--- Transfers leadership to another member. The previous leader keeps membership at the highest non-leader rank.
---@realm server
---@param group table Group record.
---@param newLeaderCharID number Character id of the new leader (must be a member).
---@return boolean
function marauth.groups:TransferLeadership(group, newLeaderCharID)
    newLeaderCharID = tonumber(newLeaderCharID)
    if ( !newLeaderCharID or !group:IsMember(newLeaderCharID) ) then return false end
    if ( group:IsLeader(newLeaderCharID) ) then return false end

    local oldLeaderCharID = group:GetLeaderCharID()
    group.leaderCharID = newLeaderCharID

    if ( group:IsMember(oldLeaderCharID) ) then
        local topRank = group.ranks[1]
        local bestSeniority = -1
        for i = 1, #group.ranks do
            local seniority = tonumber(group.ranks[i].seniority) or 0
            if ( seniority > bestSeniority ) then
                bestSeniority = seniority
                topRank = group.ranks[i]
            end
        end

        if ( istable(topRank) ) then
            self:SetMemberRank(group, oldLeaderCharID, topRank.id)
        end
    end

    self:Save(group)
    hook.Run("OnGroupLeadershipTransferred", group, oldLeaderCharID, newLeaderCharID)

    return true
end

--- Appends an announcement (newest first), trimming to the configured history length, and persists it.
---@realm server
---@param group table Group record.
---@param text string Announcement text (already sanitized).
---@param authorName string Display name of the author.
function marauth.groups:AddAnnouncement(group, text, authorName)
    table.insert(group.announcements, 1, {
        text = text,
        time = os.time(),
        author = authorName,
    })

    while ( #group.announcements > MARAUTH_CONFIG_GROUP_ANNOUNCE_HISTORY ) do
        table.remove(group.announcements)
    end

    self:Save(group)
    hook.Run("OnGroupAnnouncement", group, text)
end

--- Disbands a group: deletes member rows + the group row, tears down the shared storage, clears tags for online members, and removes it from memory.
---@realm server
---@param group table Group record.
function marauth.groups:Disband(group)
    local id = group:GetID()
    local online = self:GetOnlineMembers(group)

    self:DestroyStorage(group)

    local memberQuery = marauth.mysql:Delete(marauth.database:Table("group_members"))
    memberQuery:Where("groupID", id)
    memberQuery:Execute()

    local groupQuery = marauth.mysql:Delete(marauth.database:Table("groups"))
    groupQuery:Where("id", id)
    groupQuery:Execute()

    self:Remove(id)
    hook.Run("OnGroupDisbanded", id)

    local invited = self:ClearInvitesForGroup(id)
    for i = 1, #invited do
        local client = self:GetOnlineCharacterPlayer(invited[i])
        if ( IsValid(client) ) then
            net.Start("marauth.groups.inviteRevoked")
                net.WriteUInt(id, 32)
            net.Send(client)
        end
    end

    for i = 1, #online do
        net.Start("marauth.groups.left")
            net.WriteUInt(id, 32)
        net.Send(online[i])

        self:RefreshTag(online[i])
    end
end

--- Returns the online player whose active character has the given id, or nil.
---@realm server
---@param charID number Character id.
---@return Player|nil
function marauth.groups:GetOnlineCharacterPlayer(charID)
    charID = tonumber(charID)
    if ( !charID ) then return nil end

    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( istable(character) and character:GetID() == charID ) then
            return client
        end
    end

    return nil
end
