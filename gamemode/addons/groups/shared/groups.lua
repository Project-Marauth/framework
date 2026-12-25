---@class marauth.groups
--- Player-owned organization registry. The server owns the authoritative records and persists them; the client holds a mirror of the groups it is allowed to see. Group instances are plain tables stamped with `marauth.groups.meta` so the read accessors below work identically in both realms.
---@field stored table Group records keyed by numeric group id.
---@field meta table Shared metatable applied to every group record.
marauth.groups = marauth.groups or {}
marauth.groups.stored = marauth.groups.stored or {}
marauth.groups.meta = marauth.groups.meta or {}
marauth.groups.meta.__index = marauth.groups.meta

local GROUP = marauth.groups.meta

GROUP.__tostring = function(self)
    return "Group [" .. tostring(self.id or 0) .. "][" .. tostring(self.name or "?") .. "]"
end

-- ---------------------------------------------------------------------------
-- Registry helpers (shared)
-- ---------------------------------------------------------------------------

--- Stamps the shared metatable on a record and stores it by id. Returns the same record for chaining. Used by the server on create/load and by the client when it receives a record.
---@realm shared
---@param group table Group record (must carry a numeric `id`).
---@return table group The registered, metatable-stamped record.
function marauth.groups:Register(group)
    if ( !istable(group) ) then return end

    group.members = istable(group.members) and group.members or {}
    group.ranks = istable(group.ranks) and group.ranks or {}
    group.announcements = istable(group.announcements) and group.announcements or {}
    group.invites = istable(group.invites) and group.invites or {}

    setmetatable(group, self.meta)

    if ( isnumber(group.id) and group.id > 0 ) then
        self.stored[group.id] = group
    end

    return group
end

--- Drops a group from the registry by id.
---@realm shared
---@param id number Group id.
function marauth.groups:Remove(id)
    id = tonumber(id)
    if ( !id ) then return end

    self.stored[id] = nil
end

--- Returns the group record for an id, or nil.
---@realm shared
---@param id number Group id.
---@return table|nil
function marauth.groups:Get(id)
    id = tonumber(id)
    if ( !id ) then return nil end

    return self.stored[id]
end

--- Returns the full id -> group map (live; do not mutate).
---@realm shared
---@return table
function marauth.groups:GetAll()
    return self.stored
end

--- Returns an array of every group a character belongs to.
---@realm shared
---@param charID number Character id.
---@return table groups Array of group records (empty when none).
function marauth.groups:GetByCharID(charID)
    charID = tonumber(charID)
    local out = {}
    if ( !charID ) then return out end

    for _, group in pairs(self.stored) do
        if ( group:IsMember(charID) ) then
            out[#out + 1] = group
        end
    end

    return out
end

--- Counts the groups a character leads.
---@realm shared
---@param charID number Character id.
---@return number count
function marauth.groups:GetLedCount(charID)
    local count = 0
    for _, group in pairs(self.stored) do
        if ( group:IsLeader(charID) ) then
            count = count + 1
        end
    end

    return count
end

--- Resolves an alignment id to its registry entry, or nil.
---@realm shared
---@param id string Alignment id.
---@return table|nil
function marauth.groups:GetAlignment(id)
    if ( !isstring(id) ) then return nil end

    for i = 1, #MARAUTH_CONFIG_GROUP_ALIGNMENTS do
        if ( MARAUTH_CONFIG_GROUP_ALIGNMENTS[i].id == id ) then
            return MARAUTH_CONFIG_GROUP_ALIGNMENTS[i]
        end
    end

    return nil
end

--- Resolves an emblem id to its registry entry, or nil.
---@realm shared
---@param id string Emblem id.
---@return table|nil
function marauth.groups:GetEmblem(id)
    if ( !isstring(id) ) then return nil end

    for i = 1, #MARAUTH_CONFIG_GROUP_EMBLEMS do
        if ( MARAUTH_CONFIG_GROUP_EMBLEMS[i].id == id ) then
            return MARAUTH_CONFIG_GROUP_EMBLEMS[i]
        end
    end

    return nil
end

--- Whether a permission id is one of the registered permissions.
---@realm shared
---@param perm string Permission id.
---@return boolean
function marauth.groups:IsValidPermission(perm)
    return isstring(perm) and MARAUTH_GROUP_PERMISSION_SET[perm] == true
end

--- Trims and validates a proposed group / rank name against the configured length bounds.
---@realm shared
---@param name string Raw name.
---@param minLen? number Minimum length (defaults to the group name minimum).
---@param maxLen? number Maximum length (defaults to the group name maximum).
---@return string|nil clean The cleaned name, or nil when invalid.
function marauth.groups:SanitizeName(name, minLen, maxLen)
    if ( !isstring(name) ) then return nil end

    minLen = minLen or MARAUTH_CONFIG_GROUP_NAME_MIN
    maxLen = maxLen or MARAUTH_CONFIG_GROUP_NAME_MAX

    name = string.Trim(name)
    local len = utf8.len(name) or #name
    if ( len < minLen or len > maxLen ) then return nil end

    return name
end

--- Trims and validates a proposed group name: the length bounds of `SanitizeName`, plus the character-name rule (`marauth.character:IsValidNameText`), so a group name carries no numbers, quotation marks, backslashes, accented letters, emoji or anything else outside plain ASCII.
---@realm shared
---@param name string Raw name.
---@return string|nil clean The cleaned name, or nil when invalid.
---@return string|nil reason Why the name was refused, when it was.
function marauth.groups:SanitizeGroupName(name)
    local clean = self:SanitizeName(name)
    if ( !clean ) then
        return nil, marauth.language:Pack("groups.error.name.length", MARAUTH_CONFIG_GROUP_NAME_MIN, MARAUTH_CONFIG_GROUP_NAME_MAX)
    end

    if ( !marauth.character:IsValidNameText(clean) ) then
        return nil, "@groups.error.name.characters"
    end

    return clean
end

--- Computes the shared-storage grid dimensions for a given member count: fixed width, height grows with membership up to the configured ceiling.
---@realm shared
---@param memberCount number Current member count.
---@return number width
---@return number height
function marauth.groups:ComputeStorageDimensions(memberCount)
    memberCount = math.max(1, tonumber(memberCount) or 1)

    local perMember = math.max(1, MARAUTH_CONFIG_GROUP_STORAGE_PER_MEMBER)
    local height = MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_BASE + math.floor((memberCount - 1) / perMember)
    height = math.Clamp(height, MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_BASE, MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_MAX)

    return MARAUTH_CONFIG_GROUP_STORAGE_WIDTH, height
end

--- Builds the default rank set assigned to a freshly created group. The leader is tracked separately (by `leaderCharID`) and bypasses permission checks, so these ranks are the non-leader ladder. Returned as a fresh table each call so callers can mutate freely.
---@realm shared
---@return table ranks Array of rank definitions.
function marauth.groups:DefaultRanks()
    return {
        {
            id = "officer",
            name = "Officer",
            seniority = 50,
            permissions = {
                [MARAUTH_GROUP_PERM_INVITE]   = true,
                [MARAUTH_GROUP_PERM_KICK]     = true,
                [MARAUTH_GROUP_PERM_PROMOTE]  = true,
                [MARAUTH_GROUP_PERM_ANNOUNCE] = true,
                [MARAUTH_GROUP_PERM_STORAGE]  = true,
            },
        },
        {
            id = "member",
            name = "Member",
            seniority = 10,
            permissions = {
                [MARAUTH_GROUP_PERM_STORAGE] = true,
            },
        },
    }
end

-- ---------------------------------------------------------------------------
-- GROUP read accessors (shared: operate on the client mirror too)
-- ---------------------------------------------------------------------------

--- Returns the numeric group id (0 when unsaved).
---@realm shared
---@return number
function GROUP:GetID()
    return tonumber(self.id) or 0
end

--- Returns the group's display name.
---@realm shared
---@return string
function GROUP:GetName()
    return isstring(self.name) and self.name or "Unnamed Group"
end

--- Returns the group's identity color, falling back to white.
---@realm shared
---@return Color
function GROUP:GetColor()
    return IsColor(self.color) and self.color or MARAUTH_COLOR_WHITE
end

--- Returns the stored emblem id.
---@realm shared
---@return string
function GROUP:GetEmblemID()
    return isstring(self.emblem) and self.emblem or ""
end

--- Resolves the emblem material from the curated registry, or nil when unset / unknown.
---@realm shared
---@return IMaterial|string|nil
function GROUP:GetEmblemMaterial()
    local entry = marauth.groups:GetEmblem(self:GetEmblemID())
    return entry and entry.material or nil
end

--- Returns the alignment id.
---@realm shared
---@return string
function GROUP:GetAlignmentID()
    return isstring(self.alignment) and self.alignment or ""
end

--- Resolves the alignment registry entry, or nil.
---@realm shared
---@return table|nil
function GROUP:GetAlignment()
    return marauth.groups:GetAlignment(self:GetAlignmentID())
end

--- Returns the leader's character id (0 when none).
---@realm shared
---@return number
function GROUP:GetLeaderCharID()
    return tonumber(self.leaderCharID) or 0
end

--- Returns the backing storage inventory id (0 when none allocated yet).
---@realm shared
---@return number
function GROUP:GetInvID()
    return tonumber(self.invID) or 0
end

--- Returns the live member map (charID -> member record). Do not mutate on the client.
---@realm shared
---@return table
function GROUP:GetMembers()
    return self.members
end

--- Returns the member record for a character id, or nil.
---@realm shared
---@param charID number Character id.
---@return table|nil
function GROUP:GetMember(charID)
    charID = tonumber(charID)
    if ( !charID ) then return nil end

    return self.members[charID]
end

--- Whether a character is a member (including the leader).
---@realm shared
---@param charID number Character id.
---@return boolean
function GROUP:IsMember(charID)
    return self:GetMember(charID) != nil
end

--- Returns the current member count.
---@realm shared
---@return number
function GROUP:GetMemberCount()
    return table.Count(self.members)
end

--- Whether any member is currently connected under the given SteamID64. Members are keyed by character id and only online members carry a SteamID, so this answers "is this player already in the group?" for the invite pickers.
---@realm shared
---@param steamID64 string SteamID64 to match.
---@return boolean
function GROUP:HasMemberSteamID64(steamID64)
    if ( !isstring(steamID64) or steamID64 == "" ) then return false end

    for _, member in pairs(self.members) do
        if ( member.steamID64 == steamID64 ) then return true end
    end

    return false
end

--- Returns the group's pending invites as a charID-keyed map. The server reads the authoritative store; the client reads the mirrored copy folded in from the last payload.
---@realm shared
---@return table
function GROUP:GetInvites()
    if ( SERVER ) then return marauth.groups:GetInvites(self:GetID()) end

    return self.invites or {}
end

--- Returns the pending invite record for a character, or nil.
---@realm shared
---@param charID number Character id.
---@return table|nil
function GROUP:GetInvite(charID)
    charID = tonumber(charID)
    if ( !charID ) then return nil end

    return self:GetInvites()[charID]
end

--- Whether a character has an invite pending for this group.
---@realm shared
---@param charID number Character id.
---@return boolean
function GROUP:HasInvite(charID)
    return self:GetInvite(charID) != nil
end

--- Returns the number of invites currently pending.
---@realm shared
---@return number
function GROUP:GetInviteCount()
    return table.Count(self:GetInvites())
end

--- Whether the group is at its member cap, counting pending invites so a full group stops offering to invite.
---@realm shared
---@return boolean
function GROUP:IsFull()
    local cap = tonumber(MARAUTH_CONFIG_GROUP_MAX_MEMBERS) or 0
    if ( cap < 1 ) then return false end

    return self:GetMemberCount() + self:GetInviteCount() >= cap
end

--- Whether a character is the group's leader.
---@realm shared
---@param charID number Character id.
---@return boolean
function GROUP:IsLeader(charID)
    charID = tonumber(charID)
    return charID != nil and charID == self:GetLeaderCharID()
end

--- Returns the group's rank array.
---@realm shared
---@return table
function GROUP:GetRanks()
    return self.ranks
end

--- Returns a rank definition by id, or nil.
---@realm shared
---@param rankID string Rank id.
---@return table|nil
function GROUP:GetRank(rankID)
    if ( !isstring(rankID) ) then return nil end

    for i = 1, #self.ranks do
        if ( self.ranks[i].id == rankID ) then
            return self.ranks[i]
        end
    end

    return nil
end

--- Returns the rank id a member currently holds, or "" when not a member.
---@realm shared
---@param charID number Character id.
---@return string
function GROUP:GetMemberRankID(charID)
    local member = self:GetMember(charID)
    return ( member and isstring(member.rankID) ) and member.rankID or ""
end

--- Returns the rank definition a member holds, or nil.
---@realm shared
---@param charID number Character id.
---@return table|nil
function GROUP:GetMemberRank(charID)
    return self:GetRank(self:GetMemberRankID(charID))
end

--- Returns a member's rank name, including the group's custom leader title. The default titles come back as `@key` phrase references, so wrap the result in `marauth.language:Translate` before it is shown.
---@realm shared
---@param charID number Character id.
---@return string
function GROUP:GetRoleName(charID)
    if ( self:IsLeader(charID) ) then return self.leaderRankName or "@groups.role.leader" end

    local rank = self:GetMemberRank(charID)

    return rank and rank.name or "@groups.role.member"
end

--- Returns a member's effective seniority. The leader outranks everyone; a non-leader uses their rank seniority (0 when unknown).
---@realm shared
---@param charID number Character id.
---@return number
function GROUP:GetSeniority(charID)
    if ( self:IsLeader(charID) ) then return math.huge end

    local rank = self:GetMemberRank(charID)

    return rank and ( tonumber(rank.seniority) or 0 ) or 0
end

--- Whether a member has a permission. The leader bypasses all checks; everyone else is gated by their rank's flags.
---@realm shared
---@param charID number Character id.
---@param perm string Permission id.
---@return boolean
function GROUP:HasPermission(charID, perm)
    if ( !self:IsMember(charID) ) then return false end
    if ( self:IsLeader(charID) ) then return true end

    local rank = self:GetMemberRank(charID)
    if ( !istable(rank) or !istable(rank.permissions) ) then return false end

    return rank.permissions[perm] == true
end

--- Whether `actorCharID` is allowed to act on `targetCharID` (kick / promote). Both must be members, the actor cannot target themselves, no one may act on the leader, and a non-leader actor must strictly outrank the target by seniority.
---@realm shared
---@param actorCharID number Acting member's character id.
---@param targetCharID number Target member's character id.
---@return boolean
function GROUP:CanActOn(actorCharID, targetCharID)
    actorCharID = tonumber(actorCharID)
    targetCharID = tonumber(targetCharID)
    if ( !actorCharID or !targetCharID or actorCharID == targetCharID ) then return false end
    if ( !self:IsMember(actorCharID) or !self:IsMember(targetCharID) ) then return false end
    if ( self:IsLeader(targetCharID) ) then return false end
    if ( self:IsLeader(actorCharID) ) then return true end

    return self:GetSeniority(actorCharID) > self:GetSeniority(targetCharID)
end

--- Returns the announcement history (newest first), an array of { text, time, author }.
---@realm shared
---@return table
function GROUP:GetAnnouncements()
    return self.announcements
end

--- Builds the lightweight identity tag broadcast for a member so other systems can render group identity cheaply: id, name, color, emblem, alignment, and the member's role label.
---@realm shared
---@param charID number Character id whose role label to embed.
---@return table tag { id, name, color = {r,g,b}, emblem, alignment, role }.
function GROUP:BuildTag(charID)
    local color = self:GetColor()
    return {
        id        = self:GetID(),
        name      = self:GetName(),
        color     = { color.r, color.g, color.b },
        emblem    = self:GetEmblemID(),
        alignment = self:GetAlignmentID(),
        role      = self:GetRoleName(charID),
    }
end
