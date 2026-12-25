--- Server net handlers for the group system. Every handler is server-authoritative: it resolves the actor's character, gates the request against membership / rank permissions / seniority, applies the change through the `marauth.groups` mutators (which persist and replicate), and reports the outcome. Clients only ever request; the server decides.
---@realm server

-- ---------------------------------------------------------------------------
-- Local helpers
-- ---------------------------------------------------------------------------

--- Sends a feedback line to a player via the notifications addon when present.
---@realm server
---@param client Player Recipient.
---@param text string Message.
---@param bError? boolean Render as an alert when true.
local function notify(client, text, bError)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !marauth.notifications or !isfunction(marauth.notifications.Send) ) then return end

    local typeId = bError and ( MARAUTH_TYPE_ALERT or 1 ) or ( MARAUTH_TYPE_NOTICE or 1 )
    marauth.notifications:Send(client, text, typeId, 5)
end

--- Validates a proposed group name with `marauth.groups:SanitizeGroupName`, then checks it against the character name filter lists named in `MARAUTH_CONFIG_GROUP_NAME_FILTERS`.
---@realm server
---@param name string Raw name.
---@return string|nil clean The cleaned name, or nil when refused.
---@return string|nil reason Why the name was refused, when it was.
local function resolveGroupName(name)
    local clean, reason = marauth.groups:SanitizeGroupName(name)
    if ( !clean ) then return nil, reason end

    local bAllowed, refusal = marauth.character:CheckNameFilters(clean, MARAUTH_CONFIG_GROUP_NAME_FILTERS or {})
    if ( !bAllowed ) then return nil, refusal end

    return clean
end

--- Resolves the requesting player's active character id, or nil.
---@realm server
---@param client Player
---@return number|nil charID
local function actorCharID(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return nil end

    local id = character:GetID()

    return id > 0 and id or nil
end

--- Resolves a group the actor is a member of, notifying + returning nil when invalid or non-member.
---@realm server
---@param client Player
---@param groupID number
---@return table|nil group
---@return number|nil charID
local function memberGroup(client, groupID)
    local charID = actorCharID(client)
    if ( !charID ) then return nil end

    local group = marauth.groups:Get(tonumber(groupID))
    if ( !istable(group) or !group:IsMember(charID) ) then
        notify(client, "@groups.notify.notMember", true)
        return nil
    end

    return group, charID
end

--- Gate helper: returns the (group, charID) only when the actor holds `perm`, else notifies and returns nil.
---@realm server
---@param client Player
---@param groupID number
---@param perm string
---@return table|nil group
---@return number|nil charID
local function permittedGroup(client, groupID, perm)
    local group, charID = memberGroup(client, groupID)
    if ( !group ) then return nil end

    if ( !group:HasPermission(charID, perm) ) then
        notify(client, "@groups.notify.noPermission", true)
        return nil
    end

    return group, charID
end

-- ---------------------------------------------------------------------------
-- Detail requests
-- ---------------------------------------------------------------------------

net.Receive("marauth.groups.requestAll", function(len, client)
    local charID = actorCharID(client)
    if ( !charID ) then return end

    local owned = marauth.groups:GetByCharID(charID)
    local payloads = {}
    for i = 1, #owned do
        payloads[i] = marauth.groups:Serialize(owned[i])
    end

    local packed = sfs.encode(payloads)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.groups.detailList")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end)

net.Receive("marauth.groups.requestDetail", function(len, client)
    local groupID = net.ReadUInt(32)

    local group = memberGroup(client, groupID)
    if ( !group ) then return end

    local payload = marauth.groups:Serialize(group)

    net.Start("marauth.groups.detail")
        net.WriteTable(payload)
    net.Send(client)
end)

-- ---------------------------------------------------------------------------
-- Creation
-- ---------------------------------------------------------------------------

-- Characters with a founding in flight. The affordability test runs before `marauth.groups:Create`, but the charge only lands in its callback, so several creates sent inside that window each see the full balance and each found a group for the price of one. One founding at a time per character closes it.
local founding = {}

hook.Add("PlayerDisconnected", "marauth.groups.foundingFlag", function(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    founding[character:GetID()] = nil
end)

--- Founds a group for the requesting character. Fires `CanPlayerCreateGroup(client, name, alignmentID)` once the name and fee check, before the fee is taken; return false (and a reason) to refuse.
net.Receive("marauth.groups.create", function(len, client)
    local name = net.ReadString()
    local alignmentID = net.ReadString()
    local emblemID = net.ReadString()

    local colorTable = {}
    for i = 1, net.ReadUInt(16) do
        colorTable[i] = net.ReadDouble()
    end

    local character = client:GetCharacter()
    local charID = actorCharID(client)
    if ( !charID ) then return end

    if ( founding[charID] ) then
        notify(client, "@groups.notify.founding", true)
        return
    end

    local ledLimit = MARAUTH_CONFIG_GROUP_MAX_LED
    if ( ledLimit > 0 and marauth.groups:GetLedCount(charID) >= ledLimit ) then
        notify(client, "@groups.notify.ledLimit", true)
        return
    end

    local cleanName, nameError = resolveGroupName(name)
    if ( !cleanName ) then
        notify(client, nameError, true)
        return
    end

    if ( !marauth.groups:GetAlignment(alignmentID) ) then
        notify(client, "@groups.notify.invalidAlignment", true)
        return
    end

    if ( emblemID != nil and emblemID != "" and !marauth.groups:GetEmblem(emblemID) ) then
        notify(client, "@groups.notify.invalidEmblem", true)
        return
    end

    if ( !istable(colorTable) ) then
        notify(client, "@groups.notify.invalidColor", true)
        return
    end

    local color = Color(
        math.Clamp(tonumber(colorTable[1]) or 255, 0, 255),
        math.Clamp(tonumber(colorTable[2]) or 255, 0, 255),
        math.Clamp(tonumber(colorTable[3]) or 255, 0, 255)
    )

    local cost = MARAUTH_CONFIG_GROUP_CREATION_COST
    if ( cost > 0 and !character:HasCurrency(cost) ) then
        notify(client, marauth.language:Pack("groups.notify.cannotAfford", marauth.currency:Format(cost, true)), true)
        return
    end

    local bAllowed, refusal = hook.Run("CanPlayerCreateGroup", client, cleanName, alignmentID)
    if ( bAllowed == false ) then
        notify(client, isstring(refusal) and refusal or "@groups.notify.cannotFound", true)
        return
    end

    founding[charID] = true

    if ( cost > 0 and !character:TakeCurrency(cost, nil, "Founded a group") ) then
        founding[charID] = nil
        notify(client, "@groups.notify.moneyFailed", true)
        return
    end

    marauth.groups:Create({
        name         = cleanName,
        alignment    = alignmentID,
        emblem       = ( emblemID != nil and emblemID != "" ) and emblemID or "",
        color        = color,
        leaderCharID = charID,
        leaderName   = character:GetName(),
    }, function(success, group)
        founding[charID] = nil

        if ( !success or !istable(group) ) then
            if ( cost > 0 ) then
                character:GiveCurrency(cost, nil, "Refunded a failed group founding")
            end

            notify(client, "@groups.notify.createFailed", true)
            return
        end

        character:SetStoredSyncVar("groupActiveID", group:GetID())
        marauth.groups:Sync(group)

        if ( IsValid(client) and client:GetCharacter() == character ) then
            local payload = marauth.groups:Serialize(group)

            net.Start("marauth.groups.created")
                net.WriteTable(payload)
            net.Send(client)
        end

        notify(client, marauth.language:Pack("groups.notify.founded", group:GetName()))
    end)
end)

-- ---------------------------------------------------------------------------
-- Invites
-- ---------------------------------------------------------------------------

-- CurTime each inviting character may next send an invite: charID -> time.
local inviteReadyAt = {}

-- CurTime each group may next invite a given character: groupID -> charID -> time. Entries are pruned when read after lapsing and when the group disbands.
local reinviteReadyAt = {}

hook.Add("PlayerDisconnected", "marauth.groups.inviteCooldown", function(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    inviteReadyAt[character:GetID()] = nil
end)

--- Phrases a cooldown as its seconds form below a minute and its duration form above it, packed so the client words the wait in its own language.
---@realm server
---@param seconds number Remaining seconds.
---@param secondsKey string Phrase key taking the seconds as `{1}`.
---@param durationKey string Phrase key taking the duration as `{1}`.
---@return string notice Packed phrase reference.
local function cooldownNotice(seconds, secondsKey, durationKey)
    seconds = math.ceil(seconds)
    if ( seconds < 60 ) then
        return marauth.language:Pack(secondsKey, seconds)
    end

    return marauth.language:Pack(durationKey, marauth.util:FormatDuration(seconds))
end

--- Returns the seconds left before a group may invite a character again, pruning a lapsed entry.
---@realm server
---@param groupID number Group id.
---@param charID number Target character id.
---@return number remaining Zero when the group may invite now.
local function reinviteRemaining(groupID, charID)
    local pending = reinviteReadyAt[groupID]
    if ( !pending or !pending[charID] ) then return 0 end

    local remaining = pending[charID] - CurTime()
    if ( remaining > 0 ) then
        return remaining
    end

    pending[charID] = nil

    if ( !next(pending) ) then
        reinviteReadyAt[groupID] = nil
    end

    return 0
end

hook.Add("OnGroupDisbanded", "marauth.groups.inviteCooldown", function(groupID)
    reinviteReadyAt[tonumber(groupID) or 0] = nil
end)

--- Authorizes and sends a group invitation for both roster and world interaction callers. Fires `CanPlayerInviteToGroup(client, group, targetPlayer)` before the invite is recorded, return false (and a reason) to refuse.
---@param client Player Inviter.
---@param groupID number Group id.
---@param targetSteamID64 string Recipient SteamID64.
function marauth.groups:Invite(client, groupID, targetSteamID64)
    local group, charID = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_INVITE)
    if ( !group ) then return end

    local now = CurTime()
    local readyAt = inviteReadyAt[charID] or 0
    if ( readyAt > now ) then
        notify(client, cooldownNotice(readyAt - now, "groups.notify.invite.cooldown.seconds", "groups.notify.invite.cooldown.duration"), true)
        return
    end

    if ( group:IsFull() ) then
        notify(client, "@groups.notify.full", true)
        return
    end

    if ( !isstring(targetSteamID64) ) then return end

    local target = player.GetBySteamID64(targetSteamID64)
    if ( !marauth.util:IsValidPlayer(target) ) then
        notify(client, "@groups.notify.offline", true)
        return
    end

    local targetChar = target:GetCharacter()
    if ( !istable(targetChar) ) then
        notify(client, "@groups.notify.noCharacter", true)
        return
    end

    local targetCharID = targetChar:GetID()
    if ( group:IsMember(targetCharID) ) then
        notify(client, "@groups.notify.alreadyMember", true)
        return
    end

    if ( group:HasInvite(targetCharID) ) then
        notify(client, "@groups.notify.alreadyInvited", true)
        return
    end

    local remaining = reinviteRemaining(group:GetID(), targetCharID)
    if ( remaining > 0 ) then
        notify(client, cooldownNotice(remaining, "groups.notify.reinvite.cooldown.seconds", "groups.notify.reinvite.cooldown.duration"), true)
        return
    end

    local bInviteAllowed, inviteRefusal = hook.Run("CanPlayerInviteToGroup", client, group, target)
    if ( bInviteAllowed == false ) then
        notify(client, isstring(inviteRefusal) and inviteRefusal or "@groups.notify.cannotInvite", true)
        return
    end

    if ( !marauth.groups:AddInvite(group, targetCharID, {
        name          = targetChar:GetName(),
        steamID64     = targetSteamID64,
        inviterCharID = charID,
        inviterName   = client:GetDisplayName(target),
    }) ) then
        return
    end

    if ( MARAUTH_CONFIG_GROUP_INVITE_COOLDOWN > 0 ) then
        inviteReadyAt[charID] = now + MARAUTH_CONFIG_GROUP_INVITE_COOLDOWN
    end

    if ( MARAUTH_CONFIG_GROUP_REINVITE_COOLDOWN > 0 ) then
        local groupKey = group:GetID()
        reinviteReadyAt[groupKey] = reinviteReadyAt[groupKey] or {}
        reinviteReadyAt[groupKey][targetCharID] = now + MARAUTH_CONFIG_GROUP_REINVITE_COOLDOWN
    end

    local color = group:GetColor()

    local payload = {
        groupID     = group:GetID(),
        name        = group:GetName(),
        color       = { color.r, color.g, color.b },
        emblem      = group:GetEmblemID(),
        alignment   = group:GetAlignmentID(),
        memberCount = group:GetMemberCount(),
        inviterName = client:GetDisplayName(target),
    }

    net.Start("marauth.groups.inviteReceived")
        net.WriteTable(payload)
    net.Send(target)

    marauth.groups:Sync(group)
    notify(client, marauth.language:Pack("groups.notify.invited", target:GetDisplayName(client)))
    notify(target, marauth.language:Pack("groups.notify.invitedYou", client:GetDisplayName(target), group:GetName()))
end

net.Receive("marauth.groups.invite", function(len, client)
    local groupID = net.ReadUInt(32)
    local targetSteamID64 = net.ReadString()

    marauth.groups:Invite(client, groupID, targetSteamID64)
end)

net.Receive("marauth.groups.acceptInvite", function(len, client)
    local groupID = net.ReadUInt(32)

    local charID = actorCharID(client)
    if ( !charID ) then return end

    groupID = tonumber(groupID)
    if ( !groupID ) then return end

    local group = marauth.groups:Get(groupID)
    if ( istable(group) ) then
        marauth.groups:PruneInvites(group)
    end

    if ( !istable(group) or !group:HasInvite(charID) ) then
        marauth.groups:ClearInvite(groupID, charID)

        net.Start("marauth.groups.inviteRevoked")
            net.WriteUInt(groupID, 32)
        net.Send(client)

        notify(client, "@groups.notify.inviteExpired", true)
        return
    end

    if ( MARAUTH_CONFIG_GROUP_MAX_MEMBERS > 0 and group:GetMemberCount() >= MARAUTH_CONFIG_GROUP_MAX_MEMBERS ) then
        marauth.groups:ClearInvite(groupID, charID)

        net.Start("marauth.groups.inviteRevoked")
            net.WriteUInt(groupID, 32)
        net.Send(client)

        marauth.groups:Sync(group)
        notify(client, "@groups.notify.full", true)
        return
    end

    marauth.groups:ClearInvite(groupID, charID)

    local lowest = group.ranks[1]
    for i = 1, #group.ranks do
        if ( ( tonumber(group.ranks[i].seniority) or 0 ) < ( tonumber(lowest.seniority) or 0 ) ) then
            lowest = group.ranks[i]
        end
    end

    marauth.groups:AddMember(group, charID, lowest and lowest.id or "member")
    marauth.groups:Sync(group)
    notify(client, marauth.language:Pack("groups.notify.joined", group:GetName()))
end)

net.Receive("marauth.groups.declineInvite", function(len, client)
    local groupID = net.ReadUInt(32)

    local charID = actorCharID(client)
    if ( !charID ) then return end

    groupID = tonumber(groupID)
    local record = marauth.groups:GetInvite(groupID, charID)
    if ( !marauth.groups:ClearInvite(groupID, charID) ) then return end

    local group = marauth.groups:Get(groupID)
    if ( istable(group) ) then
        marauth.groups:Sync(group)
    end

    if ( istable(record) ) then
        local inviter = marauth.groups:GetOnlineCharacterPlayer(record.inviterCharID)
        if ( IsValid(inviter) ) then
            notify(inviter, marauth.language:Pack("groups.notify.declined", record.name))
        end
    end
end)

net.Receive("marauth.groups.revokeInvite", function(len, client)
    local groupID = net.ReadUInt(32)
    local targetCharID = net.ReadUInt(32)

    local group = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_INVITE)
    if ( !group ) then return end

    targetCharID = tonumber(targetCharID)
    if ( !targetCharID ) then return end

    local record = marauth.groups:GetInvite(group:GetID(), targetCharID)

    if ( !marauth.groups:ClearInvite(group:GetID(), targetCharID) ) then
        notify(client, "@groups.notify.inviteGone", true)
        return
    end

    local target = marauth.groups:GetOnlineCharacterPlayer(targetCharID)
    if ( IsValid(target) ) then
        net.Start("marauth.groups.inviteRevoked")
            net.WriteUInt(group:GetID(), 32)
        net.Send(target)
    end

    marauth.groups:Sync(group)
    notify(client, marauth.language:Pack("groups.notify.revoked", istable(record) and record.name or "@groups.manage.character.that"))
end)

-- ---------------------------------------------------------------------------
-- Membership management
-- ---------------------------------------------------------------------------

--- Removes a member from the actor's group. Fires `CanPlayerKickGroupMember(client, group, targetCharID)` after the seniority check, return false (and a reason) to refuse.
net.Receive("marauth.groups.kick", function(len, client)
    local groupID = net.ReadUInt(32)
    local targetCharID = net.ReadUInt(32)

    local group, charID = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_KICK)
    if ( !group ) then return end

    targetCharID = tonumber(targetCharID)
    if ( !group:CanActOn(charID, targetCharID) ) then
        notify(client, "@groups.notify.cannotKick", true)
        return
    end

    local bKickAllowed, kickRefusal = hook.Run("CanPlayerKickGroupMember", client, group, targetCharID)
    if ( bKickAllowed == false ) then
        notify(client, isstring(kickRefusal) and kickRefusal or "@groups.notify.cannotKick", true)
        return
    end

    marauth.groups:RemoveMember(group, targetCharID)
    marauth.groups:Sync(group)
    notify(client, "@groups.notify.removed")
end)

--- Changes a member's rank. Fires `CanPlayerSetGroupRank(client, group, targetCharID, rankID)` after the seniority check, return false (and a reason) to refuse.
net.Receive("marauth.groups.setRank", function(len, client)
    local groupID = net.ReadUInt(32)
    local targetCharID = net.ReadUInt(32)
    local rankID = net.ReadString()

    local group, charID = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_PROMOTE)
    if ( !group ) then return end

    targetCharID = tonumber(targetCharID)
    if ( !group:CanActOn(charID, targetCharID) ) then
        notify(client, "@groups.notify.cannotRank", true)
        return
    end

    local rank = group:GetRank(rankID)
    if ( !istable(rank) ) then
        notify(client, "@groups.notify.unknownRank", true)
        return
    end

    if ( !group:IsLeader(charID) and ( tonumber(rank.seniority) or 0 ) >= group:GetSeniority(charID) ) then
        notify(client, "@groups.notify.rankAbove", true)
        return
    end

    local bRankAllowed, rankRefusal = hook.Run("CanPlayerSetGroupRank", client, group, targetCharID, rankID)
    if ( bRankAllowed == false ) then
        notify(client, isstring(rankRefusal) and rankRefusal or "@groups.notify.cannotRank", true)
        return
    end

    marauth.groups:SetMemberRank(group, targetCharID, rankID)
    marauth.groups:Sync(group)
    notify(client, "@groups.notify.rankUpdated")
end)

net.Receive("marauth.groups.transferLeadership", function(len, client)
    local groupID = net.ReadUInt(32)
    local targetCharID = net.ReadUInt(32)

    local group, charID = memberGroup(client, groupID)
    if ( !group ) then return end

    if ( !group:IsLeader(charID) ) then
        notify(client, "@groups.notify.onlyLeaderTransfer", true)
        return
    end

    if ( !marauth.groups:TransferLeadership(group, targetCharID) ) then
        notify(client, "@groups.notify.transferFailed", true)
        return
    end

    marauth.groups:Sync(group)
    notify(client, "@groups.notify.transferred")
end)

net.Receive("marauth.groups.leave", function(len, client)
    local groupID = net.ReadUInt(32)

    local group, charID = memberGroup(client, groupID)
    if ( !group ) then return end

    if ( group:IsLeader(charID) ) then
        if ( group:GetMemberCount() > 1 ) then
            notify(client, "@groups.notify.transferFirst", true)
            return
        end

        marauth.groups:Disband(group)
        notify(client, "@groups.notify.disbanded")
        return
    end

    marauth.groups:RemoveMember(group, charID)
    marauth.groups:Sync(group)
    notify(client, "@groups.notify.left")
end)

net.Receive("marauth.groups.disband", function(len, client)
    local groupID = net.ReadUInt(32)

    local group, charID = memberGroup(client, groupID)
    if ( !group ) then return end

    if ( !group:IsLeader(charID) ) then
        notify(client, "@groups.notify.onlyLeaderDisband", true)
        return
    end

    local name = group:GetName()
    marauth.groups:Disband(group)
    notify(client, marauth.language:Pack("groups.notify.disbandedNamed", name))
end)

-- ---------------------------------------------------------------------------
-- Customization
-- ---------------------------------------------------------------------------

net.Receive("marauth.groups.customize", function(len, client)
    local groupID = net.ReadUInt(32)
    local fields = net.ReadTable()
    local requestID = net.ReadString()

    local group = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_CUSTOMIZE)
    if ( !group ) then return end
    if ( !istable(fields) ) then return end
    if ( requestID != nil and ( !isstring(requestID) or #requestID > 128 ) ) then return end

    if ( fields.name != nil and fields.name != group.name ) then
        local cleanName, nameError = resolveGroupName(fields.name)
        if ( !cleanName ) then
            notify(client, nameError, true)
            return
        end

        group.name = cleanName
    end

    if ( fields.alignment != nil ) then
        if ( !marauth.groups:GetAlignment(fields.alignment) ) then
            notify(client, "@groups.notify.invalidAlignment", true)
            return
        end

        group.alignment = fields.alignment
    end

    if ( fields.emblem != nil ) then
        if ( fields.emblem != "" and !marauth.groups:GetEmblem(fields.emblem) ) then
            notify(client, "@groups.notify.invalidEmblem", true)
            return
        end

        group.emblem = fields.emblem
    end

    if ( istable(fields.color) ) then
        group.color = Color(
            math.Clamp(tonumber(fields.color[1]) or 255, 0, 255),
            math.Clamp(tonumber(fields.color[2]) or 255, 0, 255),
            math.Clamp(tonumber(fields.color[3]) or 255, 0, 255)
        )
    end

    marauth.groups:Save(group)
    marauth.groups:Sync(group)
    notify(client, "@groups.notify.updated")

    local payload = marauth.groups:Serialize(group)

    net.Start("marauth.groups.customized")
        net.WriteTable(payload)
        net.WriteBool(requestID != nil)
        if ( requestID != nil ) then
            net.WriteString(requestID)
        end
    net.Send(client)
end)

-- ---------------------------------------------------------------------------
-- Rank editing
-- ---------------------------------------------------------------------------

--- Derives a stable, unique rank id from a display name within a group.
---@realm server
---@param group table
---@param name string
---@return string
local function deriveRankID(group, name)
    local base = string.lower(string.gsub(name, "[^%w]", ""))
    if ( base == "" ) then base = "rank" end

    local id = base
    local n = 1
    while ( group:GetRank(id) != nil ) do
        n = n + 1
        id = base .. n
    end

    return id
end

--- Validates + sanitizes an incoming permission map against the catalog and the actor's own grants (a non-leader can't grant a permission they lack).
---@realm server
---@param group table
---@param actorCharID number
---@param raw table
---@return table
local function sanitizePermissions(group, actorCharID, raw)
    local out = {}
    if ( !istable(raw) ) then return out end

    local bLeader = group:IsLeader(actorCharID)
    for i = 1, #MARAUTH_GROUP_PERMISSIONS do
        local perm = MARAUTH_GROUP_PERMISSIONS[i].id
        if ( raw[perm] == true and ( bLeader or group:HasPermission(actorCharID, perm) ) ) then
            out[perm] = true
        end
    end

    return out
end

net.Receive("marauth.groups.editRank", function(len, client)
    local groupID = net.ReadUInt(32)
    local action = net.ReadString()
    local rankData = net.ReadTable()

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    local group, charID = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_EDIT_RANKS)
    if ( !group ) then return end
    if ( !isstring(action) or !istable(rankData) ) then return end
    if ( requestID != nil and ( !isstring(requestID) or #requestID > 128 ) ) then return end

    local actorSeniority = group:GetSeniority(charID)

    local function clampSeniority(value)
        value = math.Clamp(math.floor(tonumber(value) or 1), 1, 99)
        if ( !group:IsLeader(charID) and value >= actorSeniority ) then
            value = math.max(1, actorSeniority - 1)
        end

        return value
    end

    if ( action == "editLeader" ) then
        if ( !group:IsLeader(charID) ) then
            notify(client, "@groups.notify.onlyLeaderRename", true)
            return
        end

        local name = marauth.groups:SanitizeName(rankData.name, 2, 24)
        if ( !name ) then
            notify(client, "@groups.notify.invalidRank", true)
            return
        end

        group.leaderRankName = name
    elseif ( action == "add" ) then
        if ( #group.ranks >= MARAUTH_CONFIG_GROUP_MAX_RANKS ) then
            notify(client, "@groups.notify.rankLimit", true)
            return
        end

        local name = marauth.groups:SanitizeName(rankData.name, 2, 24)
        if ( !name ) then
            notify(client, "@groups.notify.invalidRank", true)
            return
        end

        group.ranks[#group.ranks + 1] = {
            id          = deriveRankID(group, name),
            name        = name,
            seniority   = clampSeniority(rankData.seniority),
            permissions = sanitizePermissions(group, charID, rankData.permissions),
        }

    elseif ( action == "edit" ) then
        local rank = group:GetRank(rankData.id)
        if ( !istable(rank) ) then
            notify(client, "@groups.notify.unknownRank", true)
            return
        end

        if ( !group:IsLeader(charID) and ( tonumber(rank.seniority) or 0 ) >= actorSeniority ) then
            notify(client, "@groups.notify.rankEditAbove", true)
            return
        end

        if ( rankData.name != nil ) then
            local name = marauth.groups:SanitizeName(rankData.name, 2, 24)
            if ( !name ) then
                notify(client, "@groups.notify.invalidRank", true)
                return
            end

            rank.name = name
        end

        if ( rankData.seniority != nil ) then
            rank.seniority = clampSeniority(rankData.seniority)
        end

        if ( rankData.permissions != nil ) then
            rank.permissions = sanitizePermissions(group, charID, rankData.permissions)
        end

    elseif ( action == "remove" ) then
        local rank = group:GetRank(rankData.id)
        if ( !istable(rank) ) then return end

        if ( !group:IsLeader(charID) and ( tonumber(rank.seniority) or 0 ) >= actorSeniority ) then
            notify(client, "@groups.notify.rankRemoveAbove", true)
            return
        end

        for _, member in pairs(group.members) do
            if ( member.rankID == rank.id ) then
                notify(client, "@groups.notify.rankReassign", true)
                return
            end
        end

        for i = 1, #group.ranks do
            if ( group.ranks[i].id == rank.id ) then
                table.remove(group.ranks, i)
                break
            end
        end
    else
        return
    end

    marauth.groups:Save(group)
    marauth.groups:Sync(group)
    notify(client, "@groups.notify.ranksUpdated")

    local payload = marauth.groups:Serialize(group)

    net.Start("marauth.groups.rankSaved")
        net.WriteTable(payload)
        net.WriteBool(requestID != nil)
        if ( requestID != nil ) then
            net.WriteString(requestID)
        end
    net.Send(client)
end)

-- ---------------------------------------------------------------------------
-- Announcements
-- ---------------------------------------------------------------------------

net.Receive("marauth.groups.announce", function(len, client)
    local groupID = net.ReadUInt(32)
    local text = net.ReadString()

    local group = permittedGroup(client, groupID, MARAUTH_GROUP_PERM_ANNOUNCE)
    if ( !group ) then return end

    if ( !isstring(text) ) then return end

    text = string.Trim(text)
    if ( text == "" or ( utf8.len(text) or #text ) > MARAUTH_CONFIG_GROUP_ANNOUNCE_MAX ) then
        notify(client, "@groups.notify.invalidAnnouncement", true)
        return
    end

    marauth.groups:AddAnnouncement(group, text, client:GetName())
    marauth.groups:Sync(group)

    local online = marauth.groups:GetOnlineMembers(group)
    for i = 1, #online do
        notify(online[i], "[" .. group:GetName() .. "] " .. text)
    end
end)

-- ---------------------------------------------------------------------------
-- Active group + storage
-- ---------------------------------------------------------------------------

net.Receive("marauth.groups.setActive", function(len, client)
    local groupID = net.ReadUInt(32)

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    groupID = tonumber(groupID) or 0
    if ( groupID != 0 ) then
        local group = marauth.groups:Get(groupID)
        if ( !istable(group) or !group:IsMember(character:GetID()) ) then
            notify(client, "@groups.notify.notMember", true)
            return
        end
    end

    character:SetStoredSyncVar("groupActiveID", groupID)
    marauth.groups:RefreshTag(client)

    net.Start("marauth.groups.refresh")
    net.Send(client)
end)
