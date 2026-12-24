--- Server half of the staff player physgun: finding the target, carrying them every tick, and putting them down again loose or frozen.
---
--- A held player is switched to `MOVETYPE_NONE` and placed directly, the same way admin mods have always done it, because a walking player fights every position the server gives them.
---@realm server

local physgun = marauth.admin.physgun

-- Active holds keyed by holder. Server-only: clients learn what they need from `MARAUTH_PHYSGUN_VAR_HOLD`.
physgun.holds = physgun.holds or {}

-- Players frozen with the physgun, mapped to who froze them, so reloading the physgun releases your own and nobody else's.
physgun.frozen = physgun.frozen or {}

--- Whether a player's hull would be embedded in something solid at a position.
---@realm server
---@param target Player
---@param position Vector
---@return boolean bStuck
local function isStuckAt(target, position)
    local trace = util.TraceHull({
        start  = position,
        endpos = position,
        mins   = target:OBBMins(),
        maxs   = target:OBBMaxs(),
        filter = target,
        mask   = MASK_PLAYERSOLID,
    })

    return trace.StartSolid
end

--- Whether a player has open air beneath their feet. Asked with a trace rather than `IsOnGround`, because the ground flag is not maintained while the player was held at `MOVETYPE_NONE`.
---@realm server
---@param target Player
---@return boolean bAirborne
local function isAirborne(target)
    local position = target:GetPos()
    local trace = util.TraceHull({
        start  = position,
        endpos = position - Vector(0, 0, 8),
        mins   = target:OBBMins(),
        maxs   = target:OBBMaxs(),
        filter = target,
        mask   = MASK_PLAYERSOLID,
    })

    return !trace.Hit
end

--- Who should be told about a hold. An observer's grab is only shown to staff who can see observers, or the beam would give a concealed admin away.
---@realm server
---@param client Player The holder.
---@return table|nil recipients Nil to broadcast.
local function getRecipients(client)
    local observer = marauth.admin.observer
    if ( !istable(observer) or !observer:IsObserving(client) ) then return nil end

    local recipients = {}
    for _, other in player.Iterator() do
        if ( other == client or observer:CanSeeObservers(other) ) then
            recipients[#recipients + 1] = other
        end
    end

    return recipients
end

--- Finds the player a holder is aiming at. A player in plain sight always wins; with the through-walls privilege a player hidden behind world geometry can be picked too, but never past a loose prop, which the engine physgun is about to grab instead.
---@realm server
---@param client Player The holder.
---@return Player|nil target
---@return Vector|nil hitPos Where the aim ray met the target.
function physgun:FindTarget(client)
    local origin = client:GetShootPos()
    local direction = client:GetAimVector()
    local ray = direction * self:GetRange()

    local trace = util.TraceLine({
        start  = origin,
        endpos = origin + ray,
        filter = client,
        mask   = MASK_SHOT,
    })

    local hitEntity = trace.Entity
    if ( IsValid(hitEntity) and hitEntity:IsPlayer() ) then return hitEntity, trace.HitPos end

    if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN_WALLS) ) then return nil end
    if ( IsValid(hitEntity) and hitEntity:GetMoveType() == MOVETYPE_VPHYSICS ) then return nil end

    local tolerance = Vector(MARAUTH_PHYSGUN_PICK_TOLERANCE, MARAUTH_PHYSGUN_PICK_TOLERANCE, MARAUTH_PHYSGUN_PICK_TOLERANCE)
    local bestTarget, bestPos, bestDistance

    for _, target in player.Iterator() do
        if ( target == client or !target:Alive() ) then continue end

        local hitPos = util.IntersectRayWithOBB(origin, ray, target:GetPos(), angle_zero, target:OBBMins() - tolerance, target:OBBMaxs() + tolerance)
        if ( !hitPos ) then continue end

        local distance = origin:DistToSqr(hitPos)
        if ( bestDistance and distance >= bestDistance ) then continue end

        bestTarget, bestPos, bestDistance = target, hitPos, distance
    end

    return bestTarget, bestPos
end

--- Starts carrying a player. A target who was already frozen is thawed, the same way grabbing a frozen prop unfreezes it.
---@realm server
---@param client Player The holder.
---@param target Player The player to carry.
---@param hitPos Vector Where they were grabbed.
---@return boolean bStarted
function physgun:Pickup(client, target, hitPos)
    if ( self.holds[client] ) then return false end
    if ( !self:CanHold(client, target) ) then return false end

    local moveType = target:GetMoveType()
    if ( moveType == MOVETYPE_NONE ) then
        moveType = MOVETYPE_WALK
    end

    local hold = {
        target       = target,
        distance     = math.max(client:GetShootPos():Distance(hitPos), MARAUTH_PHYSGUN_MIN_DISTANCE),
        offset       = target:GetPos() - hitPos,
        moveType     = moveType,
        lastClearPos = target:GetPos(),
        bWasFrozen   = target:IsFrozen(),
    }

    self.holds[client] = hold
    self.frozen[target] = nil
    marauth.falldamage:ClearCushion(target)

    if ( hold.bWasFrozen ) then
        target:Freeze(false)
    end

    target:SetMoveType(MOVETYPE_NONE)

    local recipients = getRecipients(client)
    local syncType = recipients and marauth.sync.enums.TYPE.RECIPIENTS or marauth.sync.enums.TYPE.ALL

    client:SetSyncVar(MARAUTH_PHYSGUN_VAR_HOLD, {
        target = target,
        point  = hitPos - target:GetPos(),
    }, syncType, recipients)

    hook.Run("OnPhysgunPlayerPickup", client, target)

    return true
end

--- Puts a held player down. A player released inside a wall is moved back to the last spot they fitted, and the landing that follows a drop deals no fall damage. A change to whether they are frozen fires `OnPlayerFrozenByStaff(client, target, bFrozen)`.
---@realm server
---@param client Player The holder.
---@param bFreeze? boolean Freeze the target where they hang.
function physgun:Drop(client, bFreeze)
    local hold = self.holds[client]
    if ( !hold ) then return end

    self.holds[client] = nil

    if ( IsValid(client) ) then
        client:SetSyncVar(MARAUTH_PHYSGUN_VAR_HOLD, nil)
    end

    local target = hold.target
    if ( !IsValid(target) ) then return end

    if ( isStuckAt(target, target:GetPos()) ) then
        target:SetPos(hold.lastClearPos)
    end

    target:SetMoveType(hold.moveType)
    target:SetVelocity(-target:GetVelocity())

    if ( isAirborne(target) ) then
        marauth.falldamage:Cushion(target)
    end

    if ( bFreeze ) then
        target:Freeze(true)
        self.frozen[target] = client
        target:Notify("@admin.server.physgun.frozen", MARAUTH_TYPE_WARNING)
        hook.Run("OnPlayerFrozenByStaff", client, target, true)
    elseif ( hold.bWasFrozen ) then
        target:Notify("@admin.server.physgun.unfrozen", MARAUTH_TYPE_NOTICE)
        hook.Run("OnPlayerFrozenByStaff", client, target, false)
    end

    hook.Run("OnPhysgunPlayerDrop", client, target, bFreeze == true)
end

--- Drops whatever involves a player, whether they are holding someone or being held.
---@realm server
---@param client Player
function physgun:Abandon(client)
    self:Drop(client)

    for holder, hold in pairs(self.holds) do
        if ( hold.target == client ) then
            self:Drop(holder)
        end
    end

    self.frozen[client] = nil
    marauth.falldamage:ClearCushion(client)
end

--- Whether a hold may continue this tick. Re-checked every tick so a demotion, a weapon switch or a death ends the hold at once rather than on the next click.
---@realm server
---@param client Player The holder.
---@param target Player The held player.
---@return boolean bValid
function physgun:IsHoldValid(client, target)
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( !client:KeyDown(IN_ATTACK) ) then return false end
    if ( !self:IsPhysgun(client:GetActiveWeapon()) ) then return false end

    return self:CanHold(client, target)
end

--- Moves one held player to where the holder is pointing. Without the through-walls privilege the move is swept and stops at the first wall.
---@realm server
---@param client Player The holder.
---@param hold table The hold state.
function physgun:UpdateHold(client, hold)
    local target = hold.target
    if ( !self:IsHoldValid(client, target) ) then
        self:Drop(client)
        return
    end

    local desired = client:GetShootPos() + client:GetAimVector() * hold.distance + hold.offset

    if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN_WALLS) ) then
        local sweep = util.TraceHull({
            start  = target:GetPos(),
            endpos = desired,
            mins   = target:OBBMins(),
            maxs   = target:OBBMaxs(),
            filter = { target, client },
            mask   = MASK_PLAYERSOLID,
        })

        desired = sweep.HitPos
    end

    target:SetPos(desired)

    if ( !isStuckAt(target, desired) ) then
        hold.lastClearPos = desired
    end
end

--- Advances every hold. Runs once per tick.
---@realm server
function physgun:Think()
    for client, hold in pairs(self.holds) do
        self:UpdateHold(client, hold)
    end
end

--- Reels a held player in or out with the scroll wheel.
---@realm server
---@param client Player The holder.
---@param wheel number Scroll delta from the user command.
function physgun:Scroll(client, wheel)
    local hold = self.holds[client]
    if ( !hold or wheel == 0 ) then return end

    local step = math.max(hold.distance * MARAUTH_PHYSGUN_WHEEL_STEP, MARAUTH_PHYSGUN_WHEEL_MIN_STEP)

    hold.distance = math.Clamp(hold.distance + wheel * step, MARAUTH_PHYSGUN_MIN_DISTANCE, self:GetRange())
end

--- Left click with the physgun: grab the player under the crosshair, if there is one the holder may carry.
---@realm server
---@param client Player
function physgun:TryPickup(client)
    if ( self.holds[client] ) then return end
    if ( !self:IsPhysgun(client:GetActiveWeapon()) ) then return end
    if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN_PLAYERS) ) then return end

    local target, hitPos = self:FindTarget(client)
    if ( !IsValid(target) ) then return end

    self:Pickup(client, target, hitPos)
end

--- Right click while holding: freeze the held player in place. Does nothing without the freeze privilege, so the hold simply carries on.
---@realm server
---@param client Player
function physgun:TryFreeze(client)
    if ( !self.holds[client] ) then return end
    if ( !client:HasPrivilege(MARAUTH_PRIV_PHYSGUN_FREEZE) ) then return end

    self:Drop(client, true)
end

--- Physgun reload: unfreezes every player this holder froze with the physgun and who is still frozen.
---@realm server
---@param client Player
---@return number count Players released.
function physgun:UnfreezeAll(client)
    local count = 0

    for target, freezer in pairs(self.frozen) do
        if ( !IsValid(target) ) then
            self.frozen[target] = nil
            continue
        end

        if ( freezer != client ) then continue end

        self.frozen[target] = nil

        if ( !target:IsFrozen() ) then continue end

        target:Freeze(false)
        target:Notify("@admin.server.physgun.unfrozen", MARAUTH_TYPE_NOTICE)
        hook.Run("OnPlayerFrozenByStaff", client, target, false)
        count = count + 1
    end

    return count
end
