---@class marauth.snap
--- Placement geometry shared by every authoring tool: grid rounding, surface-edge snapping, yaw quantisation, axial tracing, and the full crosshair-to-placement resolve chain. Lives beside the tool metatable rather than in any one addon because the zone, NPC, scene and world-builder tools all need the same maths, and each previously carried its own copy.
marauth.snap = marauth.snap or {}

-- Distance a trace origin is lifted off a surface before searching sideways for an edge, so the trace does not start inside the surface it just hit.
MARAUTH_SNAP_EDGE_LIFT = 2

-- Maximum distance an axial room-bounds trace travels before giving up and reporting open air.
MARAUTH_SNAP_AXIS_MAX = 8192

--- Rounds each axis of a position to the nearest multiple of `grid`. A `grid` of zero or less is a no-op, which is how every tool spells "snapping disabled".
---@realm shared
---@param position Vector Point to snap.
---@param grid number Grid spacing in units; values <= 0 return the point unchanged.
---@return Vector position Snapped position.
function marauth.snap:ToGrid(position, grid)
    if ( !isvector(position) ) then return position end
    if ( !isnumber(grid) or grid <= 0 ) then return position end

    return Vector(
        math.Round(position.x / grid) * grid,
        math.Round(position.y / grid) * grid,
        math.Round(position.z / grid) * grid
    )
end

--- Rounds a yaw to the nearest multiple of `increment`, wrapped into 0-360. An `increment` of zero or less returns the yaw unchanged.
---@realm shared
---@param yaw number Yaw in degrees.
---@param increment number Snap increment in degrees; values <= 0 return the yaw unchanged.
---@return number yaw Snapped yaw.
function marauth.snap:Yaw(yaw, increment)
    if ( !isnumber(yaw) ) then return 0 end
    if ( !isnumber(increment) or increment <= 0 ) then return yaw end

    return ( math.Round(yaw / increment) * increment ) % 360
end

--- Traces along a single axis until solid geometry is hit, reporting the max-distance point when the trace escapes into open air.
---@realm shared
---@param origin Vector Trace start point.
---@param direction Vector Unit direction to trace along.
---@param filter Entity|Player Trace filter to ignore.
---@return Vector position Hit position, or the max-distance point when nothing was hit.
function marauth.snap:TraceAxis(origin, direction, filter)
    local trace = util.TraceLine({
        start  = origin,
        endpos = origin + direction * MARAUTH_SNAP_AXIS_MAX,
        mask   = MASK_SOLID_BRUSHONLY,
        filter = filter,
    })

    if ( trace.Hit and !trace.StartSolid ) then return trace.HitPos end

    return origin + direction * MARAUTH_SNAP_AXIS_MAX
end

--- Snaps a surface point to the nearest perpendicular surface within `radius`, i.e. the corner or edge a builder is usually aiming at. Traces the four in-plane directions from just above the hit; the closest intersection wins, so a convex corner resolves to whichever edge is nearer.
---@realm shared
---@param hitPosition Vector Surface point to snap from.
---@param hitNormal Vector Normal of the surface that was hit.
---@param radius number Maximum edge-search distance in units; values <= 0 return the point unchanged.
---@param filter Entity|Player Trace filter to ignore.
---@return Vector position Snapped position, or the original point when no edge is within range.
function marauth.snap:ToEdge(hitPosition, hitNormal, radius, filter)
    if ( !isvector(hitPosition) or !isvector(hitNormal) ) then return hitPosition end
    if ( !isnumber(radius) or radius <= 0 ) then return hitPosition end

    local angles = hitNormal:Angle()
    local right  = angles:Right()
    local up     = angles:Up()
    local origin = hitPosition + hitNormal * MARAUTH_SNAP_EDGE_LIFT

    local directions = { right, -right, up, -up }
    local bestPosition, bestDistance = nil, radius * radius

    for i = 1, #directions do
        local trace = util.TraceLine({
            start  = origin,
            endpos = origin + directions[i] * radius,
            mask   = MASK_SOLID_BRUSHONLY,
            filter = filter,
        })

        if ( !trace.Hit or trace.StartSolid ) then continue end

        local distance = trace.HitPos:DistToSqr(hitPosition)
        if ( distance < bestDistance ) then
            bestPosition, bestDistance = trace.HitPos, distance
        end
    end

    return bestPosition or hitPosition
end

--- Guesses the bounding box of the room a player is standing in by tracing all six axial directions from their eye position, then snapping the result to `grid`. Returns nil when the player is invalid.
---@realm shared
---@param client Player Player to trace outward from.
---@param grid? number Grid spacing applied to both corners; defaults to no snapping.
---@return Vector|nil mins Guessed box mins.
---@return Vector|nil maxs Guessed box maxs.
function marauth.snap:GuessBox(client, grid)
    if ( !IsValid(client) ) then return nil, nil end

    local origin = client:EyePos()

    local positiveX = self:TraceAxis(origin, Vector(1, 0, 0), client)
    local negativeX = self:TraceAxis(origin, Vector(-1, 0, 0), client)
    local positiveY = self:TraceAxis(origin, Vector(0, 1, 0), client)
    local negativeY = self:TraceAxis(origin, Vector(0, -1, 0), client)
    local positiveZ = self:TraceAxis(origin, Vector(0, 0, 1), client)
    local negativeZ = self:TraceAxis(origin, Vector(0, 0, -1), client)

    local mins = self:ToGrid(Vector(negativeX.x, negativeY.y, negativeZ.z), grid or 0)
    local maxs = self:ToGrid(Vector(positiveX.x, positiveY.y, positiveZ.z), grid or 0)

    return mins, maxs
end

--- Resolves a crosshair trace into a final placement position. With `distance` set the point is pinned that far along the eye ray (so a builder can place in mid-air); otherwise it lands on whatever the trace hit, optionally pulled to the nearest edge. Grid snapping and the vertical lift are applied last, in that order, so a lift never lands off-grid.
---@realm shared
---@param client Player Player whose eye ray anchors the air-distance mode.
---@param trace table Eye trace to resolve.
---@param options? table `grid` number, `edgeRadius` number (0 disables edge snapping), `distance` number (0 uses the traced surface), `lift` number vertical offset applied after snapping.
---@return Vector position Final placement position.
function marauth.snap:Resolve(client, trace, options)
    options = options or {}

    local position

    if ( isnumber(options.distance) and options.distance > 0 ) then
        if ( !IsValid(client) ) then return vector_origin end

        local eyePosition = client:EyePos()
        local endPosition = eyePosition + client:EyeAngles():Forward() * options.distance
        local airTrace    = util.TraceLine({
            start  = eyePosition,
            endpos = endPosition,
            mask   = MASK_SOLID_BRUSHONLY,
            filter = client,
        })

        position = airTrace.Hit and airTrace.HitPos or endPosition
    else
        if ( !istable(trace) or !isvector(trace.HitPos) ) then return vector_origin end

        position = trace.HitPos

        if ( trace.Hit and isnumber(options.edgeRadius) and options.edgeRadius > 0 ) then
            position = self:ToEdge(position, trace.HitNormal or Vector(0, 0, 1), options.edgeRadius, client)
        end
    end

    position = self:ToGrid(position, options.grid or 0)

    if ( isnumber(options.lift) and options.lift != 0 ) then
        position = position + Vector(0, 0, options.lift)
    end

    return position
end

-- Dot product against world up above which a surface counts as floor, and below whose negation it counts as ceiling. 0.7 is roughly a 45 degree slope, so a ramp reads as floor rather than wall.
MARAUTH_SNAP_FLOOR_DOT = 0.7

--- Classifies a surface from its normal, so callers can treat floors, walls and ceilings differently without each repeating the dot-product threshold.
---@realm shared
---@param normal Vector Surface normal.
---@return string surface `"floor"`, `"wall"`, or `"ceiling"`.
function marauth.snap:SurfaceType(normal)
    if ( !isvector(normal) ) then return "floor" end

    if ( normal.z >= MARAUTH_SNAP_FLOOR_DOT ) then return "floor" end
    if ( normal.z <= -MARAUTH_SNAP_FLOOR_DOT ) then return "ceiling" end

    return "wall"
end

--- Builds a placement angle whose local up axis points along `normal`, then spins it by `yaw` around that axis. This is what lets a prop lie flat against a wall or hang from a ceiling instead of standing bolt upright through it.
---@realm shared
---@param normal Vector Surface normal to align the model's up axis to.
---@param yaw? number Rotation in degrees around the normal.
---@return Angle angles
function marauth.snap:AlignToNormal(normal, yaw)
    if ( !isvector(normal) or normal:IsZero() ) then return Angle(0, yaw or 0, 0) end

    local angles = normal:Angle()
    angles.pitch = angles.pitch + 90

    if ( isnumber(yaw) and yaw != 0 ) then
        angles:RotateAroundAxis(normal, yaw)
    end

    return angles
end

--- Returns how far a rotated bounding box extends past its origin in the `-normal` direction, i.e. exactly how far the model must be pushed along the normal for its lowest face to sit flush on the surface. Works for any surface orientation because it measures along the normal rather than assuming world up, so one formula covers floors, walls, ceilings and slopes.
---@realm shared
---@param mins Vector Model OBB mins.
---@param maxs Vector Model OBB maxs.
---@param angles Angle Placement angles the box is rotated by.
---@param normal Vector Surface normal to measure along.
---@return number depth Units the model overhangs past its origin; 0 when it does not.
function marauth.snap:BoundsOffset(mins, maxs, angles, normal)
    if ( !isvector(mins) or !isvector(maxs) or !isvector(normal) ) then return 0 end

    local lowest = 0

    for i = 0, 7 do
        local corner = Vector(
            bit.band(i, 1) == 0 and mins.x or maxs.x,
            bit.band(i, 2) == 0 and mins.y or maxs.y,
            bit.band(i, 4) == 0 and mins.z or maxs.z
        )

        if ( isangle(angles) ) then
            corner:Rotate(angles)
        end

        local depth = corner:Dot(normal)
        if ( depth < lowest ) then lowest = depth end
    end

    return -lowest
end

--- Returns the world-axis-aligned box that encloses an oriented bounding box once rotated. Hull traces only accept axis-aligned extents, so a rotated model has to be widened to its enclosing AABB before it can be swept through the world.
---@realm shared
---@param mins Vector Object-space OBB mins.
---@param maxs Vector Object-space OBB maxs.
---@param angles Angle Rotation applied to the box.
---@return Vector mins Enclosing AABB mins.
---@return Vector maxs Enclosing AABB maxs.
function marauth.snap:RotatedAABB(mins, maxs, angles)
    if ( !isvector(mins) or !isvector(maxs) ) then return vector_origin, vector_origin end
    if ( !isangle(angles) or ( angles.p == 0 and angles.y == 0 and angles.r == 0 ) ) then return mins, maxs end

    local low  = Vector(math.huge, math.huge, math.huge)
    local high = Vector(-math.huge, -math.huge, -math.huge)

    for i = 0, 7 do
        local corner = Vector(
            bit.band(i, 1) == 0 and mins.x or maxs.x,
            bit.band(i, 2) == 0 and mins.y or maxs.y,
            bit.band(i, 4) == 0 and mins.z or maxs.z
        )

        corner:Rotate(angles)

        low.x  = math.min(low.x, corner.x)
        low.y  = math.min(low.y, corner.y)
        low.z  = math.min(low.z, corner.z)
        high.x = math.max(high.x, corner.x)
        high.y = math.max(high.y, corner.y)
        high.z = math.max(high.z, corner.z)
    end

    return low, high
end

--- Resolves an upright placement angle from a facing mode. `"player"` faces the placer, `"normal"` aligns to the surface the trace hit, `"zero"` leaves the yaw at world zero; anything else is treated as `"zero"`.
---@realm shared
---@param mode string Facing mode: `"player"`, `"normal"`, or `"zero"`.
---@param client Player Player placing the entity.
---@param trace table Eye trace, read for its hit normal in `"normal"` mode.
---@param increment? number Yaw snap increment in degrees; 0 or nil disables snapping.
---@return Angle angles Resolved upright angle.
function marauth.snap:ResolveAngle(mode, client, trace, increment)
    local yaw = 0

    if ( mode == "normal" and istable(trace) and isvector(trace.HitNormal) ) then
        yaw = trace.HitNormal:Angle().y
    elseif ( mode == "player" and IsValid(client) ) then
        yaw = client:EyeAngles().y + 180
    end

    return Angle(0, self:Yaw(yaw, increment or 0), 0)
end
