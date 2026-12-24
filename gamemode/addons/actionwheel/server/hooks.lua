local ADDON = ADDON
local WHEEL = marauth.actionwheel

local STOP_KEYS = {
    [IN_JUMP] = true,
    [IN_FORWARD] = true,
    [IN_BACK] = true,
    [IN_MOVELEFT] = true,
    [IN_MOVERIGHT] = true,
}

--- Ends a wheel emote when the player tries to move or jump.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( !STOP_KEYS[key] ) then return end

    WHEEL:StopEmote(client)
end
