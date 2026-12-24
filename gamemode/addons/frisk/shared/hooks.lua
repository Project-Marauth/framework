local ADDON = ADDON

local HANDS_CLASS = "marauth_hands"
local BLOCKED_KEYS = { IN_ATTACK, IN_ATTACK2, IN_RELOAD }

--- Keeps the command filter off the client while the local player is not restrained.
ADDON.hookGates = {
    StartCommand = function(_, client)
        return marauth.frisk:IsRestrained(client)
    end,
}

--- Lowers a restrained player's weapon and puts their bare hands in its place. Only runs on the server, where the weapon and raise state are owned; the client follows through the usual replication.
---@realm server
---@param client Player Restrained player.
local function disarm(client)
    local weapon = client:GetActiveWeapon()
    if ( ( !IsValid(weapon) or weapon:GetClass() != HANDS_CLASS ) and client:HasWeapon(HANDS_CLASS) ) then
        client:SelectWeapon(HANDS_CLASS)
    end

    if ( client:IsWeaponRaised() and !client:IsWeaponRaiseForced() ) then
        client:SetWeaponRaised(false)
    end
end

--- Strips attacks and reload out of a restrained player's commands on both realms, so their bound hands can't punch, grab or knock and nothing is predicted the server would refuse. On the server it also keeps them on lowered bare hands, which covers every way a restraint can start without the schema telling the framework.
---@realm shared
---@param client Player
---@param cmd CUserCmd
function ADDON:StartCommand(client, cmd)
    if ( !marauth.frisk:IsRestrained(client) ) then return end

    for i = 1, #BLOCKED_KEYS do
        cmd:RemoveKey(BLOCKED_KEYS[i])
    end

    if ( SERVER ) then
        disarm(client)
    end
end

--- A restrained player holds nothing: every switch except to bare hands is refused until they are freed.
---@realm shared
---@param client Player
---@param oldWeapon Weapon|nil
---@param newWeapon Weapon|nil
---@return boolean|nil bBlock
function ADDON:PlayerSwitchWeapon(client, oldWeapon, newWeapon)
    if ( !marauth.frisk:IsRestrained(client) ) then return end
    if ( IsValid(newWeapon) and newWeapon:GetClass() == HANDS_CLASS ) then return end

    return true
end
