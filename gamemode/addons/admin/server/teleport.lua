--- Server half of staff teleports: the clear-spot search, the move itself and the return positions.
---@realm server

local teleport = marauth.admin.teleport

-- Where each player stood before the last staff teleport moved them, keyed by SteamID64 so a reconnect does not lose it. Cleared when `/return` uses it.
teleport.returns = teleport.returns or {}

--- The entity that stands for a player in the world: their living ragdoll while they are knocked down, otherwise the player.
---@realm server
---@param client Player
---@return Entity anchor
function teleport:GetAnchor(client)
    if ( client:IsRagdolled() ) then
        local body = client:GetRagdollBody()
        if ( IsValid(body) ) then return body end
    end

    return client
end

--- Whether a player's standing hull fits at a position without touching anything solid.
---@realm server
---@param position Vector
---@param mover Player
---@return boolean bClear
function teleport:IsClearSpot(position, mover)
    local mins, maxs = mover:GetHull()
    local trace = util.TraceHull({
        start  = position,
        endpos = position,
        mins   = mins,
        maxs   = maxs,
        mask   = MASK_PLAYERSOLID,
        filter = mover,
    })

    return !trace.StartSolid and !trace.Hit
end

--- Drops a position onto the floor beneath it, or returns nil when there is none within reach.
---@realm server
---@param position Vector
---@param mover Player
---@return Vector|nil floor
function teleport:DropToFloor(position, mover)
    local mins, maxs = mover:GetHull()
    local trace = util.TraceHull({
        start  = position + Vector(0, 0, 16),
        endpos = position - Vector(0, 0, MARAUTH_TELEPORT_FLOOR_DEPTH),
        mins   = mins,
        maxs   = maxs,
        mask   = MASK_PLAYERSOLID,
        filter = mover,
    })

    if ( trace.StartSolid or !trace.Hit ) then return nil end

    return trace.HitPos + Vector(0, 0, 1)
end

--- Finds a spot a player fits in near an origin, in rings that widen outwards and starting from the side `yaw` faces. Every candidate must be in sight of the origin, so nobody lands on the far side of a wall.
---@realm server
---@param origin Vector
---@param yaw number
---@param mover Player
---@param ignore Entity|nil An entity the sight check passes through, usually whatever stands at the origin.
---@return Vector position
function teleport:FindSpotNear(origin, yaw, mover, ignore)
    local eye = origin + Vector(0, 0, 36)
    local filter = { mover, ignore }

    for ring = 0, MARAUTH_TELEPORT_RING_COUNT - 1 do
        local distance = MARAUTH_TELEPORT_RING_START + ring * MARAUTH_TELEPORT_RING_STEP

        for slot = 0, MARAUTH_TELEPORT_RING_SLOTS - 1 do
            local direction = Angle(0, yaw + slot * ( 360 / MARAUTH_TELEPORT_RING_SLOTS ), 0):Forward()
            local candidate = origin + direction * distance
            local sight = util.TraceLine({
                start  = eye,
                endpos = candidate + Vector(0, 0, 36),
                mask   = MASK_PLAYERSOLID_BRUSHONLY,
                filter = filter,
            })

            if ( !sight.Hit ) then
                local floor = self:DropToFloor(candidate, mover)
                if ( floor and self:IsClearSpot(floor, mover) ) then return floor end
            end
        end
    end

    local above = origin + Vector(0, 0, 80)
    if ( self:IsClearSpot(above, mover) ) then return above end

    return origin
end

--- Finds a spot a player fits in at a position, or as close to it as the search can manage. A clear position is kept as it is, even in mid-air, so a return puts a flying observer back where they hovered.
---@realm server
---@param position Vector
---@param mover Player
---@return Vector position
function teleport:FindSpotAt(position, mover)
    if ( self:IsClearSpot(position, mover) ) then return position end

    local floor = self:DropToFloor(position, mover) or position
    if ( self:IsClearSpot(floor, mover) ) then return floor end

    return self:FindSpotNear(position, 0, mover)
end

--- Finds a spot beside a player for someone else to arrive at, in front of where they face first.
---@realm server
---@param target Player
---@param mover Player
---@return Vector position
function teleport:FindSpotBeside(target, mover)
    local anchor = self:GetAnchor(target)

    return self:FindSpotNear(anchor:GetPos(), target:EyeAngles().y, mover, anchor)
end

--- Whether a player can be moved right now, with the reason when they cannot.
---@realm server
---@param client Player
---@return boolean bCan
---@return string|nil reason
function teleport:CanMove(client)
    if ( !IsValid(client) ) then return false, "@admin.server.teleport.gone" end
    if ( !client:Alive() ) then return false, marauth.language:Pack("admin.server.teleport.dead", client:Nick()) end
    if ( client:IsRagdolled() ) then return false, marauth.language:Pack("admin.server.teleport.knockedout", client:Nick()) end

    local bAllowed, reason = hook.Run("CanStaffTeleportPlayer", client)
    if ( bAllowed == false ) then return false, isstring(reason) and reason or marauth.language:Pack("admin.server.teleport.refused", client:Nick()) end

    return true
end

--- Moves a player, remembers where they stood so `/return` can take them back, and announces it through `OnPlayerTeleportedByStaff`.
---@realm server
---@param client Player The player being moved.
---@param position Vector
---@param angles Angle|nil Eye angles to face on arrival; nil keeps the current ones.
---@param actor Player|nil The member of staff who moved them.
---@param method string One of goto, bring, send, tp or return.
---@param subject Player|nil The player the log names: the one gone to for goto, otherwise the one moved.
---@param destination Player|nil The player sent to, for send.
---@return boolean bMoved
---@return string|nil reason
function teleport:Move(client, position, angles, actor, method, subject, destination)
    local bCan, reason = self:CanMove(client)
    if ( !bCan ) then return false, reason end

    if ( client:InVehicle() ) then
        client:ExitVehicle()
    end

    if ( method != "return" ) then
        self.returns[client:SteamID64()] = { position = client:GetPos(), angles = client:EyeAngles() }
    end

    client:SetPos(position)
    client:SetLocalVelocity(vector_origin)

    if ( angles ) then
        client:SetEyeAngles(angles)
    end

    hook.Run("OnPlayerTeleportedByStaff", actor, subject or client, method, destination)

    return true
end

--- Where a player stood before the last staff teleport moved them, if anywhere.
---@realm server
---@param client Player
---@return table|nil entry `{ position = Vector, angles = Angle }`
function teleport:GetReturn(client)
    return self.returns[client:SteamID64()]
end

--- Takes a player back to where they stood before the last staff teleport, and forgets that spot.
---@realm server
---@param client Player
---@param actor Player|nil
---@return boolean bMoved
---@return string|nil reason
function teleport:Return(client, actor)
    local entry = self:GetReturn(client)
    if ( !entry ) then return false, marauth.language:Pack("admin.server.teleport.noreturn", client:Nick()) end

    local bMoved, reason = self:Move(client, self:FindSpotAt(entry.position, client), entry.angles, actor, "return")
    if ( !bMoved ) then return false, reason end

    self.returns[client:SteamID64()] = nil

    return true
end
