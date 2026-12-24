--- Movement while a puzzle is open: the player can only walk. Shared so the client predicts the same speed.
---@realm shared
marauth.puzzle = marauth.puzzle or {}

--- Returns whether a player has a sphere puzzle open, as the server told both realms.
---@realm shared
---@param client Player
---@return boolean bActive
function marauth.puzzle:IsPlaying(client)
    return client:GetSyncVar("puzzle.active", false) == true
end

--- Holds a player at walking pace while their puzzle is open.
---@realm shared
---@param client Player
---@param moveData CMoveData
function marauth.puzzle:FilterMove(client, moveData)
    if ( !self:IsPlaying(client) ) then return end

    local speed = math.min(moveData:GetMaxClientSpeed(), client:GetWalkSpeed())
    moveData:SetMaxClientSpeed(speed)
    moveData:SetMaxSpeed(speed)
end

--- Takes the sprint key away while a puzzle is open.
---@realm shared
---@param client Player
---@param command CUserCmd
function marauth.puzzle:FilterCommand(client, command)
    if ( !self:IsPlaying(client) ) then return end

    command:RemoveKey(IN_SPEED)
end

hook.Add("SetupMove", "marauth.puzzle.walk", function(client, moveData)
    marauth.puzzle:FilterMove(client, moveData)
end)

hook.Add("StartCommand", "marauth.puzzle.walk", function(client, command)
    marauth.puzzle:FilterCommand(client, command)
end)
