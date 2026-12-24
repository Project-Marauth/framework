--- The CAMI provider side: marauth answering "may this player do this" for the whole server, and absorbing what other addons register.
---
--- Shared on purpose. `marauth.command:HasAccess` runs on both realms and reads `CAMI.PlayerHasAccess` synchronously, so the client has to be able to answer from its own mirror or every command would look denied until the server was asked.
---@realm shared

local usergroup = marauth.usergroup

--- Whether marauth is acting as this server's admin mod. Turning `MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI` off makes every hook here stand down, so an installed SAM or ULX answers instead and there is never a race between two providers.
---@realm shared
---@return boolean bProviding
local function isProviding()
    return MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI != false
end

--- Normalises whatever form of SteamID an addon passed into a SteamID64.
---@realm shared
---@param steamID any
---@return string|nil steamID64
local function toSteamID64(steamID)
    if ( !isstring(steamID) ) then return nil end
    if ( string.match(steamID, "^7656%d%d%d%d%d%d%d%d%d%d%d%d%d$") ) then return steamID end
    if ( string.match(steamID, "^STEAM_%d:%d:%d+$") ) then return util.SteamIDTo64(steamID) end

    return nil
end

--- The whole access decision in one place: does the actor's group hold the privilege, and if a target was named, does the actor outrank them.
---@realm shared
---@param actorGroupID string
---@param privilegeID string
---@param targetGroupID? string Set when the privilege acts on another player.
---@param extraInfo? table CAMI's extra-info table; `IgnoreImmunity` is honoured.
---@return boolean bAllowed
---@return string reason
function usergroup:EvaluateAccess(actorGroupID, privilegeID, targetGroupID, extraInfo)
    local group = self:GetOrDefault(actorGroupID)
    if ( !istable(group) ) then return false, "@usergroup.access.unregistered" end

    if ( !group:HasPrivilege(privilegeID) ) then
        return false, "@usergroup.access.denied"
    end

    if ( !isstring(targetGroupID) ) then return true, "@usergroup.access.granted" end

    local bIgnoreImmunity = ( istable(extraInfo) and extraInfo.IgnoreImmunity == true ) or group:HasPrivilege(MARAUTH_PRIV_IGNORE_IMMUNITY)
    if ( !self:CanTarget(actorGroupID, targetGroupID, bIgnoreImmunity) ) then
        return false, "@usergroup.access.outranks"
    end

    return true, "@usergroup.access.granted"
end

-- What each base group is reported to inherit, which is the engine's own chain.
local BASE_INHERITS = {
    [MARAUTH_USERGROUP_ID_USER]       = MARAUTH_USERGROUP_ID_USER,
    [MARAUTH_USERGROUP_ID_ADMIN]      = MARAUTH_USERGROUP_ID_USER,
    [MARAUTH_USERGROUP_ID_SUPERADMIN] = MARAUTH_USERGROUP_ID_ADMIN,
}

--- Pushes every group into CAMI so third-party addons and tools see the same tiers marauth resolves against. Called after hydration and after every mutation. A custom group is reported as inheriting its tier rather than its ladder parent, because third-party code asks CAMI "does this group inherit admin" to mean "is this an admin", and a Junior Administrator whose ladder starts at `user` must still answer yes.
---@realm shared
function usergroup:MirrorAllToCAMI()
    if ( !istable(CAMI) or !isfunction(CAMI.RegisterUsergroup) ) then return end

    for uniqueID, group in pairs(self.stored) do
        CAMI.RegisterUsergroup({
            Name     = uniqueID,
            Inherits = BASE_INHERITS[uniqueID] or group:GetTier(),
        }, "marauth")
    end
end

hook.Add("CAMI.PlayerHasAccess", "marauth.usergroup.provider", function(actorPly, privilegeName, callback, targetPly, extraInfoTbl)
    if ( !isProviding() or !isfunction(callback) ) then return end

    if ( !usergroup.bReady ) then return end

    if ( !IsValid(actorPly) or !actorPly:IsPlayer() ) then
        callback(true, "marauth: console.")
        return true
    end

    local targetGroupID = nil
    if ( IsValid(targetPly) and targetPly:IsPlayer() ) then
        targetGroupID = targetPly:GetUserGroup()
    end

    local bAllowed, reason = usergroup:EvaluateAccess(actorPly:GetEffectiveUserGroup(), privilegeName, targetGroupID, extraInfoTbl)

    callback(bAllowed, reason)

    return true
end)

if ( SERVER ) then
    hook.Add("CAMI.SteamIDHasAccess", "marauth.usergroup.provider", function(actorSteam, privilegeName, callback, targetSteam, extraInfoTbl)
        if ( !isProviding() or !isfunction(callback) ) then return end
        if ( !usergroup.bReady ) then return end

        local actorID = toSteamID64(actorSteam)
        if ( !actorID ) then return end

        local targetID = toSteamID64(targetSteam)

        usergroup:FetchStored(actorID, function(actorGroupID)
            if ( !targetID ) then
                callback(usergroup:EvaluateAccess(actorGroupID, privilegeName, nil, extraInfoTbl))
                return
            end

            usergroup:FetchStored(targetID, function(targetGroupID)
                callback(usergroup:EvaluateAccess(actorGroupID, privilegeName, targetGroupID, extraInfoTbl))
            end)
        end)

        return true
    end)
end

-- Fold in privileges declared by third-party addons so they appear in the editor and can be granted. The `GetPrivilege` guard is also what stops a loop: `RegisterPrivilege` stores locally before it mirrors into CAMI, so by the time this hook fires for our own registration the lookup already succeeds.
hook.Add("CAMI.OnPrivilegeRegistered", "marauth.usergroup.absorbPrivilege", function(privilege)
    if ( !istable(privilege) or !isstring(privilege.Name) ) then return end
    if ( usergroup:GetPrivilege(privilege.Name) ) then return end

    usergroup:RegisterPrivilege(privilege.Name, {
        name        = privilege.Name,
        description = isstring(privilege.Description) and privilege.Description or "",
        category    = MARAUTH_PRIV_CATEGORY_EXTERNAL,
        minAccess   = privilege.MinAccess,
    })
end)

-- Absorb groups another admin mod registers, so marauth can still resolve immunity and presentation for them instead of treating them as unknown. Our own registrations are skipped by source, which is what keeps `MirrorAllToCAMI` from re-entering.
hook.Add("CAMI.OnUsergroupRegistered", "marauth.usergroup.absorbGroup", function(group, source)
    if ( tostring(source) == "marauth" ) then return end
    if ( !istable(group) or !isstring(group.Name) ) then return end
    if ( usergroup:Exists(group.Name) ) then return end

    usergroup:Register({
        uniqueID = group.Name,
        name     = group.Name,
        inherits = isstring(group.Inherits) and group.Inherits or MARAUTH_USERGROUP_ID_USER,
        immunity = 0,
    })

    usergroup:RebuildLegacyTable()
end)
