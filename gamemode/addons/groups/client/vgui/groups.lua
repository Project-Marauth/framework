--- Client mirror state + request helpers. The server pushes records via `groups.detail` / `groups.detailList`; these are folded into the shared `marauth.groups` registry through `ApplyPayload`, and any open UI rebuilds off `OnGroupsUpdated`.
---@realm client

--- Folds a server detail payload into the client's mirror, normalising the color array into a Color and the member array into a charID-keyed map.
---@realm client
---@param payload table Serialized group payload.
---@return table|nil group The registered mirror record.
function marauth.groups:ApplyPayload(payload)
    if ( !istable(payload) or !tonumber(payload.id) ) then return nil end

    local color = istable(payload.color) and Color(payload.color[1] or 255, payload.color[2] or 255, payload.color[3] or 255) or MARAUTH_COLOR_WHITE

    local members = {}
    if ( istable(payload.members) ) then
        for i = 1, #payload.members do
            local member = payload.members[i]
            local charID = tonumber(member.charID)
            if ( charID ) then
                members[charID] = {
                    charID    = charID,
                    rankID    = member.rankID,
                    name      = member.name,
                    joinTime  = member.joinTime,
                    steamID64 = member.steamID64,
                }
            end
        end
    end

    local invites = {}
    if ( istable(payload.invites) ) then
        for i = 1, #payload.invites do
            local invite = payload.invites[i]
            local charID = tonumber(invite.charID)
            if ( charID ) then
                invites[charID] = {
                    charID      = charID,
                    name        = invite.name,
                    steamID64   = invite.steamID64,
                    inviterName = invite.inviterName,
                    time        = tonumber(invite.time) or 0,
                }
            end
        end
    end

    return self:Register({
        id            = tonumber(payload.id),
        name          = payload.name,
        color         = color,
        emblem        = payload.emblem,
        alignment     = payload.alignment,
        leaderCharID  = tonumber(payload.leaderCharID) or 0,
        leaderRankName = isstring(payload.leaderRankName) and payload.leaderRankName or nil,
        invID         = tonumber(payload.invID) or 0,
        createTime    = tonumber(payload.createTime) or 0,
        ranks         = istable(payload.ranks) and payload.ranks or {},
        announcements = istable(payload.announcements) and payload.announcements or {},
        members       = members,
        invites       = invites,
    })
end

-- Cache of emblem IMaterials resolved from raw paths, keyed by path. The curated registry stores paths
-- rather than materials, so this fills as the picker draws: `marauth.render.DrawMaterial` expects an
-- IMaterial (it calls `mat:GetTexture`), so each path must be converted once and reused.
marauth.groups.materialCache = marauth.groups.materialCache or {}

--- Resolves and caches emblem materials; deferred picker requests load at most one uncached material per frame and return nil while waiting.
---@realm client
---@param material IMaterial|string|nil Emblem material, or a material path (e.g. "marauth/icons/groups/lambda.png").
---@param bDeferred? boolean Limit uncached loads for picker cells.
---@return IMaterial|nil
function marauth.groups:Material(material, bDeferred)
    if ( type(material) == "IMaterial" ) then return material end
    if ( !isstring(material) or material == "" ) then return nil end

    local cached = self.materialCache[material]
    if ( cached ) then return cached end

    if ( bDeferred ) then
        local frame = FrameNumber()
        if ( self.materialLoadFrame == frame ) then return nil end

        self.materialLoadFrame = frame
    end

    local resolved = Material(material, "smooth mips")
    self.materialCache[material] = resolved

    return resolved
end

--- Returns the local player's active character id, or 0.
---@realm client
---@return number
function marauth.groups:LocalCharID()
    local character = marauth.client and marauth.client:GetCharacter()
    return istable(character) and character:GetID() or 0
end

--- Asks the server for full detail on every group the local character belongs to.
---@realm client
function marauth.groups:RequestAll()
    net.Start("marauth.groups.requestAll")
    net.SendToServer()
end

-- ---------------------------------------------------------------------------
-- Invitation queue
-- ---------------------------------------------------------------------------

-- Invites addressed to the local character, keyed by group id. A pending invitee is not a member, so the group never lands in the mirror: each entry carries its own identity payload from `groups.inviteReceived`. Session-only state that mirrors the server's own RAM-only invite store.
marauth.groups.invitations = marauth.groups.invitations or {}

--- Files an incoming invitation and announces the change so the tab can raise its chip.
---@realm client
---@param payload table { groupID, name, color = {r,g,b}, emblem, alignment, memberCount, inviterName }.
function marauth.groups:AddInvitation(payload)
    if ( !istable(payload) ) then return end

    local groupID = tonumber(payload.groupID)
    if ( !groupID ) then return end

    self.invitations[groupID] = {
        groupID     = groupID,
        name        = isstring(payload.name) and payload.name or marauth.language:Get("groups.invite.unknownGroup"),
        color       = istable(payload.color) and Color(payload.color[1] or 255, payload.color[2] or 255, payload.color[3] or 255) or MARAUTH_COLOR_WHITE,
        emblem      = payload.emblem,
        alignment   = payload.alignment,
        memberCount = tonumber(payload.memberCount) or 0,
        inviterName = isstring(payload.inviterName) and payload.inviterName or marauth.language:Get("groups.invite.someone"),
        time        = os.time(),
    }

    hook.Run("OnGroupInvitesUpdated")
end

--- Drops an invitation from the queue.
---@realm client
---@param groupID number
function marauth.groups:ClearInvitation(groupID)
    groupID = tonumber(groupID)
    if ( !groupID or !self.invitations[groupID] ) then return end

    self.invitations[groupID] = nil
    hook.Run("OnGroupInvitesUpdated")
end

--- Returns the live invitations, newest first, pruning any that lapsed or that the local character already resolved by another route.
---@realm client
---@return table invitations Array of invitation records.
function marauth.groups:GetInvitations()
    local expire = tonumber(MARAUTH_CONFIG_GROUP_INVITE_EXPIRE) or 0
    local charID = self:LocalCharID()
    local now = os.time()
    local out = {}
    local stale = {}

    for groupID, invitation in pairs(self.invitations) do
        local group = self:Get(groupID)
        local bJoined = istable(group) and group:IsMember(charID)
        local bExpired = expire > 0 and ( now - invitation.time ) >= expire

        if ( bJoined or bExpired ) then
            stale[#stale + 1] = groupID
            continue
        end

        out[#out + 1] = invitation
    end

    for i = 1, #stale do
        self.invitations[stale[i]] = nil
    end

    if ( #stale > 0 and !self.bAnnouncingPrune ) then
        self.bAnnouncingPrune = true
        hook.Run("OnGroupInvitesUpdated")
        self.bAnnouncingPrune = false
    end

    table.sort(out, function(a, b) return a.time > b.time end)

    return out
end

--- Returns how many invitations are outstanding.
---@realm client
---@return number
function marauth.groups:GetInvitationCount()
    return #self:GetInvitations()
end

--- Returns the seconds left before an invitation lapses, or nil when invites never expire.
---@realm client
---@param invitation table Invitation record.
---@return number|nil
function marauth.groups:GetInvitationTimeLeft(invitation)
    local expire = tonumber(MARAUTH_CONFIG_GROUP_INVITE_EXPIRE) or 0
    if ( expire < 1 or !istable(invitation) ) then return nil end

    return math.max(0, expire - ( os.time() - ( tonumber(invitation.time) or 0 ) ))
end

--- Accepts an invitation. The queue entry is dropped optimistically; the server is authoritative and corrects with a notification if the invite lapsed.
---@realm client
---@param groupID number
function marauth.groups:AcceptInvitation(groupID)
    net.Start("marauth.groups.acceptInvite")
        net.WriteUInt(tonumber(groupID) or 0, 32)
    net.SendToServer()

    self:ClearInvitation(groupID)
end

--- Declines an invitation.
---@realm client
---@param groupID number
function marauth.groups:DeclineInvitation(groupID)
    net.Start("marauth.groups.declineInvite")
        net.WriteUInt(tonumber(groupID) or 0, 32)
    net.SendToServer()

    self:ClearInvitation(groupID)
end
