local ADDON = ADDON
local POSING = marauth.posing

local BLOCKED_KEYS = { IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_DUCK, IN_SPEED, IN_WALK, IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT }

--- Keeps the command filter off the client while the local player is not posing.
ADDON.hookGates = {
    StartCommand = function(_, client)
        return POSING:IsPosing(client)
    end,
}

--- Feeds a held pose to the animation service.
---@realm shared
---@param client Player
---@return number|nil sequence
---@return number|nil cycle
---@return number|nil yaw
function ADDON:GetPlayerPose(client)
    return POSING:ResolveFrame(client)
end

--- Strips movement, crouch and attacks out of a posing player's commands on both realms, so nothing is predicted that the server would refuse. Jump is left in; the server reads it as the stand-up input.
---@realm shared
---@param client Player
---@param cmd CUserCmd
function ADDON:StartCommand(client, cmd)
    if ( !POSING:IsPosing(client) ) then return end

    cmd:ClearMovement()

    for i = 1, #BLOCKED_KEYS do
        cmd:RemoveKey(BLOCKED_KEYS[i])
    end
end

--- Keeps the hidden weapon in hand while posing.
---@realm shared
---@param client Player
---@return boolean|nil bBlock
function ADDON:PlayerSwitchWeapon(client)
    if ( POSING:IsPosing(client) ) then return true end
end
