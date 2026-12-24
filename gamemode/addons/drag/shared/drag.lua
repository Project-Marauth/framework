---@class marauth.drag
--- Dragging restrained people: anyone with a character may take hold of a person the schema reports as restrained, from the entity action menu, and pull them along. A standing player keeps walking under the engine's own movement, so they still climb stairs and stop at walls, and the same steering runs on both realms so their client predicts it. An unconscious body is pulled by the chest instead. This shared file holds the replicated reads and that steering; the server half lives in `sv_drag.lua`.
marauth.drag = marauth.drag or {}

--- Returns the player holding `client`, or nil when nobody is or the holder is outside this client's view.
---@realm shared
---@param client Player Player to test.
---@return Player|nil dragger
function marauth.drag:GetDragger(client)
    local dragger = client:GetSyncVar(MARAUTH_DRAG_VAR_DRAGGER, nil)

    return IsValid(dragger) and dragger or nil
end

--- Returns the player `client` is holding, or nil when they hold nobody or that person is outside this client's view.
---@realm shared
---@param client Player Player to test.
---@return Player|nil target
function marauth.drag:GetTarget(client)
    local target = client:GetSyncVar(MARAUTH_DRAG_VAR_TARGET, nil)

    return IsValid(target) and target or nil
end

--- Strips what a held player can't do on their own and keeps their crouch matched to the dragger's so low gaps fit them both, and takes running, jumping and attacks from the dragger. Run from `StartCommand` on both realms so the client predicts it.
---@realm shared
---@param client Player
---@param command CUserCmd
function marauth.drag:FilterCommand(client, command)
    local dragger = self:GetDragger(client)
    if ( dragger ) then
        command:ClearMovement()
        command:RemoveKey(IN_SPEED + IN_JUMP)

        if ( dragger:Crouching() ) then
            command:AddKey(IN_DUCK)
        else
            command:RemoveKey(IN_DUCK)
        end

        return
    end

    if ( self:GetTarget(client) ) then
        command:RemoveKey(IN_SPEED + IN_JUMP + IN_ATTACK + IN_ATTACK2)
    end
end

--- Slows a dragger below the walk speed of the person they hold, since the engine only lets `SetupMove` lower a player's speed and a held player has to be able to close the gap.
---@realm shared
---@param client Player
---@param moveData CMoveData
function marauth.drag:FilterDraggerMove(client, moveData)
    local target = self:GetTarget(client)
    if ( !target ) then return end

    local speed = math.min(client:GetWalkSpeed(), target:GetWalkSpeed()) * MARAUTH_CONFIG_DRAG_SPEED_FACTOR

    moveData:SetMaxClientSpeed(math.min(moveData:GetMaxClientSpeed(), speed))
end

--- Walks a held player towards their dragger, faster the further behind they fall up to their own walk speed, and leaves them standing inside the follow distance. Their movement stays the engine's, so stairs, slopes and walls all behave. Run from `SetupMove` on both realms so the client predicts it.
---@realm shared
---@param client Player
---@param moveData CMoveData
function marauth.drag:FilterMove(client, moveData)
    local dragger = self:GetDragger(client)
    if ( !dragger ) then
        self:FilterDraggerMove(client, moveData)
        return
    end

    if ( client:GetMoveType() != MOVETYPE_WALK ) then return end

    local offset = dragger:GetPos() - client:GetPos()
    offset.z = 0

    local gap = offset:Length() - MARAUTH_CONFIG_DRAG_FOLLOW_DISTANCE
    if ( gap <= 0 ) then return end

    local speed = math.min(gap * MARAUTH_CONFIG_DRAG_PULL_RATE, client:GetWalkSpeed())
    local heading = math.rad(offset:Angle().y - moveData:GetMoveAngles().y)

    moveData:SetMaxClientSpeed(speed)
    moveData:SetForwardSpeed(math.cos(heading) * speed)
    moveData:SetSideSpeed(-math.sin(heading) * speed)
end
