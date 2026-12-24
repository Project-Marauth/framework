--- Ring run, after the Combine tripmine's hologram: guide the glowing orb along a chain of blue hoops laid over the sphere, without touching a rim, to the glyph at the far end. While hacking, a fuse burns along the same path and reaches the end as the time runs out. The corridor is the arcs between neighbouring ring centres thickened to the orb's reach, and the server replays every stretch of a path in sub-steps against that same corridor.
---@realm shared

local vector = marauth.puzzle.vector

-- Seconds between two path samples the client sends, and the forgiveness the server gives a rim so sub-steps never cost an honest player.
local SAMPLE_INTERVAL = 0.05
local TOUCH_FORGIVENESS = 0.01

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

-- The orb is safe on the first ring while it is let go.
local HOME_RADIUS = 0.001

-- Tries a ring gets to land clear, laid chains before the straight fallback, and how far a ring must sit from every ring but its neighbour, in ring radii.
local RING_TRIES = 100
local CHAIN_TRIES = 20
local RING_CLEARANCE = 2.2

-- Alpha share a piece keeps when it sits on the far side of the sphere.
local FAR_ALPHA = 0.3

-- Share of a ring's radius its inner hoop is drawn at, and the size of the glyph on the last ring, in units.
local INNER_HOOP = 0.72
local GOAL_GLYPH = 0.7

local SOUND_TOUCH = "buttons/combine_button2.wav"
local SOUND_PASS = "buttons/blip1.wav"

local TYPE = {}
TYPE.name = "@puzzle.ring_run.name"
TYPE.hint = "@puzzle.ring_run.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "node", "ice", "@puzzle.ring_run.legend.drag" }, { "lock", "ice", "@puzzle.ring_run.legend.reach" }, { "warning", "red", "@puzzle.ring_run.legend.rim" } }

TYPE.tiers = {
    { rings = 5, step = 0.45, turn = 0.5, radius = 0.17, orbRadius = 0.04, maxSpeed = 1.6, grab = 0.2 },
    { rings = 7, step = 0.42, turn = 0.7, radius = 0.15, orbRadius = 0.04, maxSpeed = 1.6, grab = 0.2 },
    { rings = 9, step = 0.4, turn = 0.9, radius = 0.13, orbRadius = 0.04, maxSpeed = 1.6, grab = 0.2 },
    { rings = 11, step = 0.38, turn = 1.1, radius = 0.11, orbRadius = 0.04, maxSpeed = 1.6, grab = 0.2 },
}

TYPE.ease = {
    radius = { 0.01, 0.2 },
}

--- Walks a distance along the great circle from `centre` towards `heading`, and returns where it lands and the heading it arrives on.
---@param centre table
---@param heading table
---@param distance number
---@return table centre
---@return table heading
local function advance(centre, heading, distance)
    local normal = vector.Normalize(vector.Cross(centre, heading))

    return vector.Rotate(centre, normal, distance), vector.Rotate(heading, normal, distance)
end

--- Returns the spherical distance from a point to the short great-circle arc between two directions.
---@param point table
---@param from table
---@param to table
---@return number distance
local function arcDistance(point, from, to)
    local normal = vector.Normalize(vector.Cross(from, to))
    if ( !normal ) then return vector.Angle(point, from) end

    local along = vector.Dot(point, normal)
    local endDistance = math.min(vector.Angle(point, from), vector.Angle(point, to))
    local projected = vector.Normalize({
        point[1] - normal[1] * along,
        point[2] - normal[2] * along,
        point[3] - normal[3] * along,
    })
    if ( !projected ) then return endDistance end

    local arc = vector.Angle(from, to)
    if ( vector.Angle(from, projected) + vector.Angle(projected, to) > arc + 1e-6 ) then return endDistance end

    return math.asin(math.Clamp(math.abs(along), 0, 1))
end

--- Returns whether a direction lies in the corridor: within `reach` of the arc between some two neighbouring ring centres, the arc ends being ring centres too.
---@param rings table
---@param point table
---@param reach number
---@return boolean bInside
local function inCorridor(rings, point, reach)
    for i = 1, #rings - 1 do
        if ( arcDistance(point, rings[i], rings[i + 1]) <= reach ) then return true end
    end

    return false
end

--- Returns the highest ring at or beyond `progress` whose centre the point is within `width` of, or `progress` when none is.
---@param rings table
---@param point table
---@param width number
---@param progress number
---@return number progress
local function reachRings(rings, point, width, progress)
    local reached = progress

    for i = progress + 1, #rings do
        if ( vector.Angle(point, rings[i]) <= width ) then reached = i end
    end

    return reached
end

--- Returns whether a candidate ring clears every ring placed before the one it follows, so the corridor never touches itself.
---@param rings table Rings placed so far.
---@param candidate table
---@param radius number
---@return boolean bClear
local function ringClear(rings, candidate, radius)
    for i = 1, #rings - 1 do
        if ( vector.Angle(candidate, rings[i]) < RING_CLEARANCE * radius ) then return false end
    end

    return true
end

--- Tries to place the next ring a step on along the heading, turning the heading a random amount each try, and returns the ring with the heading it leaves on, or nil when every try lands on an earlier ring.
---@param random table
---@param rings table Rings placed so far.
---@param centre table The last ring placed.
---@param heading table
---@param knobs table
---@param turnLimit number Largest heading change per ring, in radians.
---@return table|nil ring
---@return table|nil heading
local function placeRing(random, rings, centre, heading, knobs, turnLimit)
    for _ = 1, RING_TRIES do
        local turned = vector.Rotate(heading, centre, random:Range(-turnLimit, turnLimit))
        local ring, nextHeading = advance(centre, turned, knobs.step)
        if ( ringClear(rings, ring, knobs.radius) ) then return ring, nextHeading end
    end

    return nil, nil
end

--- Lays one chain of rings from a start near the front of the sphere, or returns nil when a ring cannot be placed clear of the others.
---@param random table
---@param knobs table
---@param turnLimit number Largest heading change per ring, in radians.
---@return table|nil rings
local function buildChain(random, knobs, turnLimit)
    local start = vector.Normalize({ 1, random:Range(-0.35, 0.35), random:Range(-0.35, 0.35) })
    local side = vector.Normalize(vector.Cross(start, { 0, 0, 1 }))
    local heading = vector.Rotate(side, start, random:Range(0, math.pi * 2))
    local rings = { start }
    local centre = start

    for _ = 2, knobs.rings do
        local ring, nextHeading = placeRing(random, rings, centre, heading, knobs, turnLimit)
        if ( !ring ) then return nil end

        rings[#rings + 1] = ring
        centre = ring
        heading = nextHeading
    end

    return rings
end

--- Lays the rings of a chain, laying it again a bounded number of times when a ring keeps landing on another, and falls back to a straight chain, which never touches itself.
---@param random table
---@param knobs table
---@return table rings
local function layChain(random, knobs)
    for _ = 1, CHAIN_TRIES do
        local rings = buildChain(random, knobs, knobs.turn)
        if ( rings ) then return rings end
    end

    return buildChain(random, knobs, 0)
end

--- Replays the orb from its last accepted place to a new place in sub-steps, and returns whether it stays in the corridor and the progress it earns on the way.
---@param state table
---@param target table Where the orb ends up.
---@return string status A MARAUTH_PUZZLE_MOVE_* code.
---@return number progress
local function replay(state, target)
    local steps = math.max(1, math.ceil(vector.Angle(state.orb, target) / ( state.width * 0.5 )))
    local reach = state.width + TOUCH_FORGIVENESS
    local progress = state.progress

    for i = 1, steps do
        local point = vector.Slerp(state.orb, target, i / steps)
        if ( !inCorridor(state.rings, point, reach) ) then return MARAUTH_PUZZLE_MOVE_MISTAKE, progress end

        progress = reachRings(state.rings, point, state.width, progress)
        if ( progress == #state.rings ) then return MARAUTH_PUZZLE_MOVE_SOLVED, progress end
    end

    return MARAUTH_PUZZLE_MOVE_OK, progress
end

--- Sends the orb back to the first ring after a touch, and resets the progress with it.
---@param state table
---@param time number
---@return string status
---@return table update
local function sendHome(state, time)
    state.orb = state.start
    state.bHeld = false
    state.lastTime = time
    state.progress = 1
    state.travelled = 0

    return MARAUTH_PUZZLE_MOVE_MISTAKE, { reset = true }
end

--- Lays a chain of rings on the sphere, with the orb on the first ring.
---@realm shared
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local rings = layChain(random, knobs)

    return {
        rings = rings,
        start = rings[1],
        orb = rings[1],
        radius = knobs.radius,
        orbRadius = knobs.orbRadius,
        width = knobs.radius - knobs.orbRadius,
        grab = knobs.grab,
        maxSpeed = knobs.maxSpeed,
        progress = 1,
        lastTime = 0,
        grabAt = 0,
        travelled = 0,
        bHeld = false,
    }
end

--- Carries on after the player stepped away: the time away is not replayed, and the orb is let go.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
    state.bHeld = false
end

--- Everything in this puzzle is in plain sight, so the client sees the whole chain.
---@param state table
---@return table view
function TYPE:GetView(state)
    return {
        rings = state.rings,
        start = state.start,
        orb = state.orb,
        radius = state.radius,
        orbRadius = state.orbRadius,
        width = state.width,
        grab = state.grab,
        maxSpeed = state.maxSpeed,
        progress = state.progress,
    }
end

--- Plays one move: `{ "grab", time, direction }`, `{ "path", time, direction }`, `{ "drop", time }` or `{ "reset", time }`. A move out of order, too fast, from a hand that is not holding the orb, or grabbing out of reach is refused, which drops the rest of its batch. A path that leaves the corridor is a touch.
---@param state table
---@param move table
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    local kind = move[1]
    local time = tonumber(move[2])
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end

    if ( kind == "reset" ) then
        if ( !state.bHeld and vector.Angle(state.orb, state.start) <= HOME_RADIUS ) then
            state.lastTime = time
            return MARAUTH_PUZZLE_MOVE_OK
        end

        return sendHome(state, time)
    end

    if ( kind == "drop" ) then
        if ( !state.bHeld ) then return nil end

        state.bHeld = false
        state.lastTime = time

        return MARAUTH_PUZZLE_MOVE_OK
    end

    local direction = vector.Read(move[3])
    if ( !direction ) then return nil end

    if ( kind == "grab" ) then
        if ( state.bHeld or vector.Angle(direction, state.orb) > state.grab ) then return nil end

        state.bHeld = true
        state.lastTime = time
        state.grabAt = time
        state.travelled = 0

        return MARAUTH_PUZZLE_MOVE_OK
    end

    if ( kind != "path" or !state.bHeld ) then return nil end

    local stride = vector.Angle(state.orb, direction)
    if ( stride > state.maxSpeed * ( time - state.lastTime ) * 1.25 + 0.05 ) then return nil end
    if ( state.travelled + stride > state.maxSpeed * ( time - state.grabAt ) * 1.25 + 0.05 ) then return nil end

    local status, progress = replay(state, direction)
    if ( status == MARAUTH_PUZZLE_MOVE_MISTAKE ) then return sendHome(state, time) end

    local update
    if ( progress != state.progress ) then update = { progress = progress } end

    state.progress = progress
    state.travelled = state.travelled + stride
    state.orb = direction
    state.lastTime = time

    return status, update
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("ring_run", TYPE)
    return
end

--- Returns a palette colour at a share of full strength, dimmed again when its piece sits on the far side of the sphere.
---@param frame table
---@param direction table
---@param color Color
---@param share number
---@return Color color
local function pieceColor(frame, direction, color, share)
    local strength = share * ( frame:Facing(direction) > 0 and 1 or FAR_ALPHA )

    return Color(color.r, color.g, color.b, 255 * math.Clamp(strength, 0, 1))
end

--- Returns where the fuse has burnt to along the chain: the ring it has passed, and the point it burns at. Nil when the puzzle is not timed.
---@param view table
---@param frame table
---@return number|nil passed
---@return table|nil point
local function fuseAt(view, frame)
    local session = frame.session
    if ( session.mode != MARAUTH_PUZZLE_MODE_HACK or !session.deadline ) then return nil end

    local span = session.deadline - session.startedAt
    if ( span <= 0 ) then return nil end

    local burnt = math.Clamp(frame.time / span, 0, 1) * ( #view.rings - 1 )
    local passed = math.min(#view.rings - 1, math.floor(burnt) + 1)

    return passed, vector.Slerp(view.rings[passed], view.rings[passed + 1], burnt - ( passed - 1 ))
end

--- Sends the orb back to the first ring the moment the client sees a touch, and tells the server.
---@param view table
---@param frame table
local function touchHome(view, frame)
    view.orb = view.start
    view.bHeld = false
    view.progress = 1
    frame:Send({ "reset", frame.time })
    frame:Feedback("reset", { sound = SOUND_TOUCH, direction = view.start })
end

--- Turns the mouse into moves: grab the orb under the cursor, drag it no faster than the server allows, sample its path, drop it on release, and send it home on a touch.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    local time = frame.time

    if ( !view.bHeld ) then
        frame:Hover(vector.Angle(frame.cursor, view.orb) <= view.grab and "orb" or nil, { direction = view.orb })
    end

    if ( !view.bHeld and frame.bLeftPressed and vector.Angle(frame.cursor, view.orb) <= view.grab ) then
        view.bHeld = true
        view.lastSample = time
        view.lastMove = time
        frame:Send({ "grab", time, view.orb })
        frame:Press("grab", { direction = view.orb })
    end

    if ( view.bHeld ) then
        local step = view.maxSpeed * math.max(0, time - ( view.lastMove or time ))
        local gap = vector.Angle(view.orb, frame.cursor)
        view.orb = ( gap <= step ) and frame.cursor or vector.Slerp(view.orb, frame.cursor, step / gap)
        view.lastMove = time

        if ( time - view.lastSample >= SAMPLE_INTERVAL ) then
            view.lastSample = time
            frame:Send({ "path", time, view.orb })
            frame:Input()
        end

        if ( frame.bLeftReleased ) then
            view.bHeld = false
            frame:Send({ "path", time, view.orb })
            frame:Send({ "drop", time })
            frame:Press("drop", { direction = view.orb })
        end
    end

    if ( !inCorridor(view.rings, view.orb, view.width) ) then
        touchHome(view, frame)
    end
end

--- Applies the server's answer: a reset sends the orb home, and a progress update lights the rings the orb has passed.
---@param view table
---@param update table
function TYPE:OnUpdate(view, update, frame)
    if ( update.reset ) then
        view.orb = view.start
        view.bHeld = false
        view.progress = 1

        return
    end

    if ( !isnumber(update.progress) ) then return end

    if ( update.progress > view.progress ) then
        frame:Feedback("progress", { sound = SOUND_PASS, count = update.progress - 1, total = #view.rings - 1, direction = view.rings[update.progress] })
    end

    view.progress = update.progress
end

--- Draws the path as a faint line, each ring as a double blue hoop (dim once passed, white for the next one to reach), the glyph on the last ring, the orb as a bright point in a halo, and the fuse: the burnt stretch of the path in red behind a flickering spark. Brightness and the doubled hoop mark the next ring as well as colour does.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local colors = frame.colors
    local count = #view.rings

    for i = 1, count - 1 do
        frame:DrawArc(view.rings[i], view.rings[i + 1], pieceColor(frame, view.rings[i], colors.cyan, 0.25 * frame:Appear(i)), 1.01, 0.06)
    end

    for i, ring in ipairs(view.rings) do
        local shown = frame:Appear(i)
        if ( shown > 0 ) then
            local bNext = i == view.progress + 1
            local bPassed = i <= view.progress
            local color = pieceColor(frame, ring, bNext and colors.white or colors.blue, shown * ( bPassed and 0.35 or 1 ))

            frame:DrawRing(ring, view.radius, color, 24, bNext and 0.16 or 0.12)
            frame:DrawRing(ring, view.radius * INNER_HOOP, pieceColor(frame, ring, colors.cyan, shown * ( bPassed and 0.2 or 0.7 )), 20, 0.07)

            if ( bPassed ) then
                frame:DrawGlow(ring, 0.5, pieceColor(frame, ring, colors.cyan, shown * 0.6), 1.01)
            end
        end
    end

    local goal = view.rings[count]
    frame:DrawGlyph(goal, "lock", GOAL_GLYPH, pieceColor(frame, goal, colors.ice, frame:Appear(count)), 1.08)

    local passed, spark = fuseAt(view, frame)
    if ( passed ) then
        for i = 1, passed - 1 do
            frame:DrawArc(view.rings[i], view.rings[i + 1], pieceColor(frame, view.rings[i], colors.red, 0.8), 1.02, 0.1)
        end

        frame:DrawArc(view.rings[passed], spark, pieceColor(frame, spark, colors.red, 0.8), 1.02, 0.1)
        frame:DrawGlow(spark, 1.1 + math.sin(frame.age * 31) * 0.3, pieceColor(frame, spark, colors.warm, 1), 1.02)
        frame:DrawGlow(spark, 2.2, pieceColor(frame, spark, colors.red, 0.8), 1.02)
    end

    local orb = pieceColor(frame, view.orb, view.bHeld and colors.white or colors.ice, 1)

    frame:DrawPoint(view.orb, frame.radius * view.orbRadius * 1.6, orb, 1.02)
    frame:DrawGlow(view.orb, 2.4, pieceColor(frame, view.orb, colors.blue, 1), 1.02)
    frame:DrawRing(view.orb, view.orbRadius * 2, orb, 12, 0.07, 1.02)
end

marauth.puzzle:RegisterType("ring_run", TYPE)
