---@class marauth.admin.duty
--- Staff duty. `/offduty` lets a member of staff play as an ordinary player: every privilege, immunity and engine tier check on the acting side resolves through the `user` group, so noclip, observer mode, ESP, the physics and tool guns, the spawn and context menus, the admin panel and every staff command close until `/onduty` hands them back.
---
--- The assigned group never changes, so nothing is written to the database and the access gate, ban immunity and everyone else's view of the account stay exactly as they were. The switch is the `GetPlayerEffectiveUserGroup` seam in the usergroup service; the flag is a broadcast SyncVar so both realms answer the same way.
---@realm shared
---@field remembered table<string, boolean> Server only. SteamID64s that were off duty when they disconnected, so a reconnect within the same server session keeps them off duty.
marauth.admin = marauth.admin or {}
marauth.admin.duty = marauth.admin.duty or {}

MARAUTH_DUTY_VAR_OFF = "duty.off"

local duty = marauth.admin.duty

--- Whether a player is currently off duty.
---@realm shared
---@param client Player
---@return boolean bOffDuty
function duty:IsOffDuty(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    return client:GetSyncVar(MARAUTH_DUTY_VAR_OFF, false) == true
end

--- Privileges that do not count towards duty eligibility, because holding them changes nothing about how someone plays once they are in the server.
---@type table<string, boolean>
duty.ignoredPrivileges = {
    [MARAUTH_PRIV_WORKSHOP_EXEMPT] = true,
}

--- Whether a group grants anything the plain `user` group does not, ignoring `duty.ignoredPrivileges`. This is what lets groups that inherit from `user` with low immunity, such as creative crew with noclip and the build tools, go off duty like staff.
---@realm shared
---@param group table The group record to inspect.
---@return boolean bElevated
function duty:GrantsBeyondUser(group)
    local base = marauth.usergroup:Get(MARAUTH_USERGROUP_ID_USER)
    if ( !istable(base) ) then return false end

    for privilegeID in pairs(marauth.usergroup.privileges) do
        if ( self.ignoredPrivileges[privilegeID] ) then continue end
        if ( !group:HasPrivilege(privilegeID) or base:HasPrivilege(privilegeID) ) then continue end

        return true
    end

    return false
end

--- Whether a player's assigned group carries any authority worth setting aside: a staff tier, staff immunity, or any privilege beyond the `user` group. Reads the assigned group, not the effective one, so an off-duty player can still go back on duty.
---@realm shared
---@param client Player
---@return boolean bEligible
function duty:IsDutyEligible(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    local group = client:GetAssignedUsergroupData()
    if ( !istable(group) ) then return false end
    if ( group:IsStaff() or group:GetInheritanceRoot() != MARAUTH_USERGROUP_ID_USER ) then return true end

    return self:GrantsBeyondUser(group)
end

--- Resolves an off-duty player's authority through the plain `user` group, and answers nothing for everyone else.
---@realm shared
---@param client Player
---@return string|nil groupID
function duty:GetEffectiveUserGroup(client)
    if ( client:GetSyncVar(MARAUTH_DUTY_VAR_OFF, false) != true ) then return end

    return MARAUTH_USERGROUP_ID_USER
end

hook.Add("GetPlayerEffectiveUserGroup", "marauth.admin.duty", function(client)
    return duty:GetEffectiveUserGroup(client)
end)
