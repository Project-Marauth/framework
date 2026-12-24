--- Server side of staff duty: flipping the flag, taking away what a player only holds as staff, handing it back, and remembering an off-duty player across a reconnect.
---@realm server

local duty = marauth.admin.duty

duty.remembered = duty.remembered or {}

local STAFF_WEAPONS = {
    { class = "gmod_tool", privilege = MARAUTH_PRIV_TOOLGUN },
    { class = "gmod_camera", privilege = MARAUTH_PRIV_TOOLGUN },
    { class = "weapon_physgun", privilege = MARAUTH_PRIV_PHYSGUN },
}

--- Takes away everything a player only holds as staff: observer concealment, noclip, an admin physgun hold and the build weapons the spawn loadout gave them. Runs after the flag is set, so every privilege check in here already answers as a plain user and a weapon the `user` group is granted stays.
---@realm server
---@param client Player
function duty:StripStaffState(client)
    local observer = marauth.admin.observer
    if ( istable(observer) ) then
        if ( observer:IsFlagged(client) ) then
            observer:Exit(client, false)
        end

        observer:RefreshTransmit()
    end

    local physgun = marauth.admin.physgun
    if ( istable(physgun) and isfunction(physgun.Drop) ) then
        physgun:Drop(client)
    end

    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then
        client:SetMoveType(MOVETYPE_WALK)
    end

    for i = 1, #STAFF_WEAPONS do
        local entry = STAFF_WEAPONS[i]
        if ( client:HasPrivilege(entry.privilege) ) then continue end
        if ( !client:HasWeapon(entry.class) ) then continue end

        client:StripWeapon(entry.class)
    end
end

--- Gives back the build weapons the spawn loadout hands staff, for whichever of them the player's group grants. Mirrors `GM:PlayerSpawn` so coming back on duty does not need a respawn.
---@realm server
---@param client Player
function duty:RestoreStaffState(client)
    local observer = marauth.admin.observer
    if ( istable(observer) ) then
        observer:RefreshTransmit()
    end

    if ( !client:Alive() ) then return end

    for i = 1, #STAFF_WEAPONS do
        local entry = STAFF_WEAPONS[i]
        if ( !client:HasPrivilege(entry.privilege) ) then continue end
        if ( client:HasWeapon(entry.class) ) then continue end

        client:Give(entry.class)
    end
end

--- Puts a player on or off duty. Fires `OnPlayerDutyChanged(client, bOnDuty)` when the state actually moved.
---@realm server
---@param client Player
---@param bOffDuty boolean True to go off duty, false to come back on.
---@return boolean bChanged
---@return string|nil reason Why nothing changed.
function duty:SetOffDuty(client, bOffDuty)
    if ( !marauth.util:IsValidPlayer(client) ) then return false, "@admin.server.duty.invalidplayer" end

    bOffDuty = bOffDuty == true

    if ( bOffDuty and !self:IsDutyEligible(client) ) then return false, "@admin.server.duty.ineligible" end

    if ( self:IsOffDuty(client) == bOffDuty ) then
        return false, bOffDuty and "@admin.server.duty.alreadyoff" or "@admin.server.duty.alreadyon"
    end

    client:SetSyncVar(MARAUTH_DUTY_VAR_OFF, bOffDuty)

    if ( bOffDuty ) then
        self.remembered[client:SteamID64()] = true
        self:StripStaffState(client)
    else
        self.remembered[client:SteamID64()] = nil
        self:RestoreStaffState(client)
    end

    marauth.util:Print("[DUTY] " .. client:Nick() .. " (" .. client:SteamID64() .. ") went " .. ( bOffDuty and "off" or "on" ) .. " duty.")
    hook.Run("OnPlayerDutyChanged", client, !bOffDuty)

    return true
end

--- Restores the off-duty flag for a player who left while off duty, before their first spawn hands out the staff loadout.
---@realm server
---@param client Player
function duty:OnPlayerInitialSpawn(client)
    if ( !self.remembered[client:SteamID64()] ) then return end

    client:SetSyncVar(MARAUTH_DUTY_VAR_OFF, true)
end

--- Drops a stale off-duty flag once the player no longer holds any staff group, so a later promotion does not start them silently off duty.
---@realm server
---@param client Player
function duty:OnPlayerUsergroupChanged(client)
    if ( !IsValid(client) ) then return end

    if ( !self:IsOffDuty(client) ) then
        self:RestoreStaffState(client)
        return
    end

    if ( self:IsDutyEligible(client) ) then return end

    client:SetSyncVar(MARAUTH_DUTY_VAR_OFF, false)
    self.remembered[client:SteamID64()] = nil
end

hook.Add("PlayerInitialSpawn", "marauth.admin.duty.restore", function(client)
    duty:OnPlayerInitialSpawn(client)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.admin.duty.usergroup", function(client)
    duty:OnPlayerUsergroupChanged(client)
end)
