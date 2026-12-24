--- Net handlers behind the Usergroups panel. Authority is re-derived from privileges on every call rather than trusted from the client, and the two escalation guards - you cannot outrank yourself, and you cannot grant what you do not hold - are enforced here as well as in the editor.
---@realm server

local usergroup = marauth.usergroup

--- Replies to a caller with a one-line outcome.
---@realm server
---@param client Player
---@param bSuccess boolean
---@param message string
---@param token? number The editor's request number, echoed so it knows which of its edits this answers.
local function respond(client, bSuccess, message, token)
    net.Start("marauth.usergroup.result")
        net.WriteBool(bSuccess == true)
        net.WriteString(message)
        net.WriteBool(token != nil)
        if ( token != nil ) then
            net.WriteUInt(token, 32)
        end
    net.Send(client)
end

--- Reads the request number an editor attached to an edit, or nil when it is missing or not a plausible counter.
---@realm server
---@param token any
---@return number|nil token
local function readToken(token)
    token = tonumber(token)
    if ( !token or token != math.floor(token) or token < 1 or token > 2 ^ 31 ) then return nil end

    return token
end

--- Whether a caller may change the group registry at all.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canManage(client)
    return marauth.util:IsValidPlayer(client) and client:HasPrivilege(MARAUTH_PRIV_MANAGE_USERGROUPS)
end

--- Whether a caller may move players between groups.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canAssign(client)
    return marauth.util:IsValidPlayer(client) and client:HasPrivilege(MARAUTH_PRIV_ASSIGN_USERGROUPS)
end

--- Gate that tells the caller why nothing happened rather than dropping the request in silence, since a silent drop is indistinguishable from a broken panel.
---@realm server
---@param client Player
---@param bAllowed boolean Result of the matching `can*` check.
---@param what string What the caller was trying to do, for the message.
---@return boolean bAllowed
local function gate(client, bAllowed, what)
    if ( bAllowed ) then return true end

    if ( marauth.util:IsValidPlayer(client) ) then
        respond(client, false, marauth.language:Pack("usergroup.gate.denied", what))
    end

    return false
end

--- Whether a caller stands at the top tier, which may edit, assign and grant anything, its own group included.
---@realm server
---@param client Player
---@return boolean bOwner
local function isOwner(client)
    local group = client:GetUsergroupData()

    return istable(group) and group:IsOwner()
end

--- Whether a caller stands above a group. Editing or assigning a group at or above your own standing is how an admin would quietly promote themselves, so it is refused everywhere rather than only in the editor. The top tier stands above everything. Immunity and tier are both checked, see `CanActorManage`.
---@realm server
---@param client Player
---@param groupID string
---@return boolean bAllowed
local function outranks(client, groupID)
    return usergroup:CanActorManage(client, usergroup:Get(groupID))
end

--- Whether a caller may give a group a tier. Nobody may raise a group above their own tier, and only the top tier may make another group top tier, since that group would then hold everything.
---@realm server
---@param client Player
---@param tier string
---@return boolean bAllowed
local function canSetTier(client, tier)
    if ( !usergroup:IsValidTier(tier) ) then return false end
    if ( isOwner(client) ) then return true end
    if ( tier == MARAUTH_USERGROUP_ID_SUPERADMIN ) then return false end

    local actorGroup = client:GetUsergroupData()
    if ( !istable(actorGroup) ) then return false end

    return usergroup:CompareTiers(tier, actorGroup:GetTier()) <= 0
end

--- Whether a caller may point a group at `parentID`. Inheritance is a grant channel that `filterGrants` cannot see: it filters the `allow` set an editor submits, but a group inherits every privilege of its parent chain regardless of what that set holds. Without this gate a moderator holding only `manage`/`assign` could create a group parented to `superadmin`, give it an immunity below their own so `outranks` waves the assignment through, and put their own account in it - a complete escalation in two messages. Both halves matter: the immunity comparison keeps the existing "you cannot reach above yourself" rule, and the tier comparison is the backstop for a registry whose immunities were configured out of order, since a group's engine tier is what actually decides `MeetsMinAccess`.
---@realm server
---@param client Player
---@param parentID string
---@return boolean bAllowed
local function canParentTo(client, parentID)
    if ( parentID == "" ) then return true end

    local parent = usergroup:Get(usergroup:SanitizeID(parentID))
    if ( !istable(parent) ) then return false end
    if ( isOwner(client) ) then return true end

    if ( client:GetImmunity() <= parent:GetImmunity() ) then return false end

    local actorGroup = client:GetUsergroupData()
    if ( !istable(actorGroup) ) then return false end
    if ( parent:IsOwner() ) then return false end

    return usergroup:CompareTiers(parent:GetTier(), actorGroup:GetTier()) <= 0
end

--- Drops any new grant the actor does not themselves hold, so nobody can hand out a privilege they were never given. Grants the group already has are kept whoever submits the set, since the editor always sends the whole set and keeping an existing grant hands out nothing new. Denials are left alone: taking access away is always safe. A wildcard grant is reserved for superadmin-rooted staff, because it would otherwise be a way to smuggle in every privilege at once.
---@realm server
---@param client Player
---@param raw table Proposed allow set.
---@param current? table The group's allow set before the edit.
---@return table filtered
---@return number dropped How many new grants were refused.
local function filterGrants(client, raw, current)
    local out = {}
    local dropped = 0
    if ( !istable(raw) ) then return out, dropped end

    current = istable(current) and current or {}

    local bRoot = isOwner(client)

    for privilegeID, value in pairs(raw) do
        if ( value != true or !isstring(privilegeID) ) then continue end

        if ( current[privilegeID] == true ) then
            out[privilegeID] = true
            continue
        end

        local bAllowed = false

        if ( string.sub(privilegeID, -1) == "*" ) then
            bAllowed = bRoot
        else
            bAllowed = client:HasPrivilege(privilegeID)
        end

        if ( bAllowed ) then
            out[privilegeID] = true
        else
            dropped = dropped + 1
        end
    end

    return out, dropped
end

net.Receive("marauth.usergroup.request", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    usergroup:Broadcast(client)
end)

net.Receive("marauth.usergroup.create", function(len, client)
    local uniqueID = net.ReadString()
    local name = net.ReadString()
    local inherits = net.ReadString()
    local immunity = net.ReadUInt(8)
    local tier = net.ReadString()

    if ( !gate(client, canManage(client), "@usergroup.gate.manage") ) then return end

    immunity = math.Clamp(math.floor(tonumber(immunity) or 0), 0, 100)
    if ( immunity >= client:GetImmunity() and !isOwner(client) ) then
        return respond(client, false, "@usergroup.create.ceiling")
    end

    if ( inherits != nil and !canParentTo(client, inherits) ) then
        return respond(client, false, "@usergroup.create.parent")
    end

    if ( tier != nil and !canSetTier(client, tier) ) then
        return respond(client, false, "@usergroup.create.tier")
    end

    local bSuccess, result = usergroup:Create(uniqueID, name, inherits, immunity, client, tier)
    if ( !bSuccess ) then
        return respond(client, false, isstring(result) and result or "@usergroup.create.failed")
    end

    respond(client, true, marauth.language:Pack("usergroup.create.sent", result.uniqueID))
end)

net.Receive("marauth.usergroup.edit", function(len, client)
    local uniqueID = net.ReadString()
    local changes = net.ReadTable()

    local token
    if ( net.ReadBool() ) then
        token = net.ReadUInt(32)
    end

    token = readToken(token)

    if ( !marauth.util:IsValidPlayer(client) ) then return end

    if ( !canManage(client) ) then
        return respond(client, false, marauth.language:Pack("usergroup.gate.denied", "@usergroup.gate.manage"), token)
    end

    if ( !isstring(uniqueID) or !istable(changes) ) then
        return respond(client, false, "@usergroup.edit.malformed", token)
    end

    if ( !outranks(client, uniqueID) ) then
        return respond(client, false, "@usergroup.edit.ceiling", token)
    end

    if ( changes.immunity != nil and math.floor(tonumber(changes.immunity) or 0) >= client:GetImmunity() and !isOwner(client) ) then
        return respond(client, false, "@usergroup.edit.raise", token)
    end

    if ( changes.inherits != nil and !canParentTo(client, changes.inherits) ) then
        return respond(client, false, "@usergroup.edit.parent", token)
    end

    if ( changes.tier != nil and !canSetTier(client, changes.tier) ) then
        return respond(client, false, "@usergroup.tier.ceiling", token)
    end

    local dropped = 0

    if ( istable(changes.allow) ) then
        local group = usergroup:Get(uniqueID)
        changes.allow, dropped = filterGrants(client, changes.allow, istable(group) and group.allow or nil)
    end

    local bSuccess, reason = usergroup:Edit(uniqueID, changes, client)
    if ( !bSuccess ) then
        return respond(client, false, isstring(reason) and reason or "@usergroup.edit.failed", token)
    end

    if ( dropped > 0 ) then
        return respond(client, false, marauth.language:Pack(dropped == 1 and "usergroup.edit.dropped.one" or "usergroup.edit.dropped.other", uniqueID, dropped), token)
    end

    respond(client, true, marauth.language:Pack("usergroup.edit.done", uniqueID), token)
end)

net.Receive("marauth.usergroup.resetConfig", function(len, client)
    local uniqueID = net.ReadString()
    if ( !gate(client, canManage(client), "@usergroup.gate.manage") ) then return end
    if ( !isstring(uniqueID) ) then return end

    if ( !outranks(client, uniqueID) ) then
        return respond(client, false, "@usergroup.reset.config.ceiling")
    end

    local changes = usergroup:BuildConfigChanges(uniqueID)
    if ( !changes ) then
        return respond(client, false, marauth.language:Pack("usergroup.config.missing", uniqueID))
    end

    if ( changes.immunity >= client:GetImmunity() and !isOwner(client) ) then
        return respond(client, false, marauth.language:Pack("usergroup.config.ceiling", uniqueID))
    end

    if ( changes.inherits != nil and !canParentTo(client, changes.inherits) ) then
        return respond(client, false, marauth.language:Pack("usergroup.config.parent", uniqueID))
    end

    if ( changes.tier != nil and !canSetTier(client, changes.tier) ) then
        return respond(client, false, marauth.language:Pack("usergroup.config.tier", uniqueID))
    end

    local group = usergroup:Get(uniqueID)
    local dropped = 0
    changes.allow, dropped = filterGrants(client, changes.allow, istable(group) and group.allow or nil)

    local bSuccess, reason = usergroup:Edit(uniqueID, changes, client)
    if ( !bSuccess ) then
        return respond(client, false, isstring(reason) and reason or "@usergroup.reset.config.failed")
    end

    if ( dropped > 0 ) then
        return respond(client, false, marauth.language:Pack(dropped == 1 and "usergroup.reset.config.dropped.one" or "usergroup.reset.config.dropped.other", uniqueID, dropped))
    end

    respond(client, true, marauth.language:Pack("usergroup.reset.config.done", uniqueID))
end)

net.Receive("marauth.usergroup.delete", function(len, client)
    local uniqueID = net.ReadString()
    if ( !gate(client, canManage(client), "@usergroup.gate.manage") ) then return end
    if ( !isstring(uniqueID) ) then return end

    if ( !outranks(client, uniqueID) ) then
        return respond(client, false, "@usergroup.delete.ceiling")
    end

    local bSuccess, reason = usergroup:Delete(uniqueID, client)
    if ( !bSuccess ) then
        return respond(client, false, isstring(reason) and reason or "@usergroup.delete.failed")
    end

    respond(client, true, marauth.language:Pack("usergroup.delete.done", uniqueID))
end)

net.Receive("marauth.usergroup.assign", function(len, client)
    local steamID64 = net.ReadString()
    local groupID = net.ReadString()

    if ( !gate(client, canAssign(client), "@usergroup.gate.assign") ) then return end
    if ( !isstring(steamID64) or !isstring(groupID) ) then return end

    if ( !usergroup:Exists(groupID) ) then
        return respond(client, false, "@usergroup.group.none")
    end

    if ( !outranks(client, groupID) ) then
        return respond(client, false, "@usergroup.assign.ceiling")
    end

    local bPermitted, permitReason = usergroup:CheckAssignable(client, steamID64, groupID)
    if ( !bPermitted ) then
        return respond(client, false, permitReason)
    end

    local target = player.GetBySteamID64(steamID64)
    if ( IsValid(target) and !client:CanTarget(target) ) then
        return respond(client, false, "@usergroup.assign.outranks")
    end

    if ( !IsValid(target) ) then
        usergroup:FetchStored(steamID64, function(currentGroupID)
            if ( !IsValid(client) ) then return end

            if ( !usergroup:CanTarget(client:GetUserGroup(), currentGroupID, client:HasPrivilege(MARAUTH_PRIV_IGNORE_IMMUNITY)) ) then
                return respond(client, false, "@usergroup.assign.current")
            end

            local bOk, reason = usergroup:Assign(steamID64, groupID, client)
            respond(client, bOk, bOk and marauth.language:Pack("usergroup.assign.done", steamID64, groupID) or ( isstring(reason) and reason or "@usergroup.assign.failed" ))
        end)

        return
    end

    local bSuccess, reason = usergroup:Assign(steamID64, groupID, client)
    if ( !bSuccess ) then
        return respond(client, false, isstring(reason) and reason or "@usergroup.assign.failed")
    end

    respond(client, true, marauth.language:Pack("usergroup.assign.done", target:Nick(), groupID))
end)

net.Receive("marauth.usergroup.players", function(len, client)
    local search = net.ReadString()
    local offset = net.ReadDouble()

    if ( !canAssign(client) ) then return end

    local page = math.max(0, math.floor(tonumber(offset) or 0))

    usergroup:FetchKnownPlayers(isstring(search) and search or "", page, function(rows, bMore)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        net.Start("marauth.usergroup.playerList")
            net.WriteTable(rows, true)
            net.WriteDouble(page)
            net.WriteBool(bMore)
        net.Send(client)
    end)
end)
