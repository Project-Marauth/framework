local ADDON = ADDON

--- Whether `client` holds someone or is held, the only time the drag filters do anything.
---@param client Player
---@return boolean bInvolved
local function IsInvolved(_, client)
    return client:GetSyncVar(MARAUTH_DRAG_VAR_DRAGGER, nil) != nil or client:GetSyncVar(MARAUTH_DRAG_VAR_TARGET, nil) != nil
end

--- Keeps the per-command filters off the client while the local player is not part of a drag.
ADDON.hookGates = {
    StartCommand = IsInvolved,
    SetupMove = IsInvolved,
}

--- Applies the limits of holding or being held to a command.
---@realm shared
---@param client Player
---@param command CUserCmd
function ADDON:StartCommand(client, command)
    marauth.drag:FilterCommand(client, command)
end

--- Steers a held player towards their dragger.
---@realm shared
---@param client Player
---@param moveData CMoveData
function ADDON:SetupMove(client, moveData)
    marauth.drag:FilterMove(client, moveData)
end
