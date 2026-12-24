--- Player-facing surface for the usergroup system. These are the methods feature code should call - `client:HasPrivilege(...)` instead of `client:IsAdmin()`, `client:CanTarget(other)` instead of comparing ranks by hand.
---@realm shared

local PLAYER = marauth.player.meta

--- The usergroup the player's authority resolves through right now. Normally the assigned group; a `GetPlayerEffectiveUserGroup(client)` listener may answer another group id, which is how off-duty staff play as a plain user without losing their assignment. Every privilege, immunity and engine tier check on the acting side goes through this.
---@realm shared
---@return string groupID
function PLAYER:GetEffectiveUserGroup()
    local override = hook.Run("GetPlayerEffectiveUserGroup", self)
    if ( isstring(override) and override != "" ) then return override end

    return self:GetUserGroup()
end

--- The player's live group record, falling back to `user` so callers never have to nil-check an unknown or not-yet-hydrated group. Resolves the effective group, so an off-duty member of staff reads as the group they are playing as.
---@realm shared
---@return table|nil group
function PLAYER:GetUsergroupData()
    return marauth.usergroup:GetOrDefault(self:GetEffectiveUserGroup())
end

--- The record of the group the player is actually assigned, ignoring any effective-group override. For the few checks that must see through off-duty play, such as who may go back on duty.
---@realm shared
---@return table|nil group
function PLAYER:GetAssignedUsergroupData()
    return marauth.usergroup:GetOrDefault(self:GetUserGroup())
end

--- Whether the player holds a privilege. Bots and the listen-server host are never elevated implicitly; give the host a group if they need one.
---@realm shared
---@param privilegeID string One of the `MARAUTH_PRIV_*` ids.
---@return boolean bHas
function PLAYER:HasPrivilege(privilegeID)
    local group = self:GetUsergroupData()
    if ( !istable(group) ) then
        return marauth.usergroup:MeetsMinAccess(self:IsSuperAdmin() and MARAUTH_USERGROUP_ID_SUPERADMIN or ( self:IsAdmin() and MARAUTH_USERGROUP_ID_ADMIN or MARAUTH_USERGROUP_ID_USER ), privilegeID)
    end

    return group:HasPrivilege(privilegeID)
end

--- The player's immunity.
---@realm shared
---@return number immunity
function PLAYER:GetImmunity()
    local group = self:GetUsergroupData()
    return istable(group) and group:GetImmunity() or 0
end

--- Whether this player may act on another. Acting on yourself is always allowed; otherwise the actor must strictly outrank the target, unless they hold `MARAUTH_PRIV_IGNORE_IMMUNITY`.
---@realm shared
---@param target Player The player being acted on.
---@return boolean bAllowed
function PLAYER:CanTarget(target)
    if ( !IsValid(target) or !target:IsPlayer() ) then return false end
    if ( target == self ) then return true end

    return marauth.usergroup:CanTarget(self:GetEffectiveUserGroup(), target:GetUserGroup(), self:HasPrivilege(MARAUTH_PRIV_IGNORE_IMMUNITY))
end

--- Whether the player's group counts as staff for coarse checks. Prefer a specific privilege where one exists; this is for the places that genuinely only need "is this person on the team".
---@realm shared
---@return boolean bStaff
function PLAYER:IsStaff()
    local group = self:GetUsergroupData()
    return istable(group) and group:IsStaff() or false
end

-- ---------------------------------------------------------------------------
-- Engine tier checks, resolved through the group's tier
-- ---------------------------------------------------------------------------
-- The engine's `IsAdmin` / `IsSuperAdmin` compare the usergroup name against the two literal strings, so a custom `moderator` group reads as a plain user - to the engine, to every third-party addon that never heard of marauth, and to CAMI's own fallback access handler. Resolving them through the group's tier instead is what makes a custom hierarchy actually mean something outside this service. The tier is stated per group, apart from the privilege ladder, so a Junior Administrator that inherits `user` still reads as an admin here.
-- The originals are stashed once behind an `or` guard so repeated file reloads never wrap a wrapper, matching how `SetUserGroup` is handled in the player service. They stay reachable as `IsAdminInternal` / `IsSuperAdminInternal` for anything that genuinely wants the raw engine answer.
-- Deliberately *not* extended to `IsUserGroup`: that is an exact-match question and plenty of addons rely on it staying exact. Ask `GetUsergroupData():InheritsFrom(id)` when you want the inheriting form.

PLAYER.IsAdminInternal = PLAYER.IsAdminInternal or PLAYER.IsAdmin
PLAYER.IsSuperAdminInternal = PLAYER.IsSuperAdminInternal or PLAYER.IsSuperAdmin

--- Whether the player's group resolves to the `admin` tier or above. Drop-in replacement for the engine method.
---@realm shared
---@return boolean bAdmin
function PLAYER:IsAdmin()
    local group = marauth.usergroup:Get(self:GetEffectiveUserGroup())

    if ( !istable(group) ) then return self:IsAdminInternal() end

    local tier = group:GetTier()

    return tier == MARAUTH_USERGROUP_ID_ADMIN or tier == MARAUTH_USERGROUP_ID_SUPERADMIN
end

--- Whether the player's group resolves to the `superadmin` tier. Drop-in replacement for the engine method.
---@realm shared
---@return boolean bSuperAdmin
function PLAYER:IsSuperAdmin()
    local group = marauth.usergroup:Get(self:GetEffectiveUserGroup())
    if ( !istable(group) ) then return self:IsSuperAdminInternal() end

    return group:GetTier() == MARAUTH_USERGROUP_ID_SUPERADMIN
end
