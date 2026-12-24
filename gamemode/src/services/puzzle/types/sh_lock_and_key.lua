--- Lock and key, after the Combine locker's hologram: two blue points stand on spokes from the sphere's core, a key and a lock. Drag either one across the sphere until the two meet, past the red spokes that stand in the way, and the red spokes sweep the surface, faster on every tier, dragging blade trails on the harder ones. A touch from one sends both points back to where they started. The red spokes move by a fixed rule from the layout and the time, so the server replays every stretch of a point's path, the time it sat still included, against where they really were.
---@realm shared

local vector = marauth.puzzle.vector

-- Seconds between two path samples the client sends, and the forgiveness the server gives a touch so prediction never costs an honest player.
local SAMPLE_INTERVAL = 0.05
local TOUCH_FORGIVENESS = 0.02

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

-- A point is safe while it sits on its starting place.
local HOME_RADIUS = 0.001

local TYPE = {}
TYPE.name = "@puzzle.lock_and_key.name"
TYPE.hint = "@puzzle.lock_and_key.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "key", "ice", "@puzzle.lock_and_key.legend.drag" }, { "warning", "red", "@puzzle.lock_and_key.legend.clear" } }

TYPE.tiers = {
    { drifters = 4, drift = 0.12, trail = 0, hazard = 0.2, separation = 1.7, maxSpeed = 2.4, lockRadius = 0.14, grab = 0.22 },
    { drifters = 6, drift = 0.25, trail = 0, hazard = 0.22, separation = 2.0, maxSpeed = 2.4, lockRadius = 0.13, grab = 0.2 },
    { drifters = 8, drift = 0.45, trail = 0.5, hazard = 0.24, separation = 2.3, maxSpeed = 2.4, lockRadius = 0.12, grab = 0.2 },
    { drifters = 10, drift = 0.7, trail = 0.8, hazard = 0.26, separation = 2.6, maxSpeed = 2.4, lockRadius = 0.11, grab = 0.18 },
}

TYPE.ease = {
    drift = { -0.04, 0.08 },
    trail = { -0.05, 0 },
    hazard = { -0.01, 0.16 },
}

-- A blade trail's reach as a share of its spoke's at the head; it narrows to half of that at its tail.
local BLADE_SHARE = 0.55

-- Share of the red spokes laid across the straight way from the key to the lock, and how far to its side they may sit, in radians.
local BLOCKING_SHARE = 0.6
local BLOCKING_SPREAD = 0.45

--- Returns where a red spoke points at a time.
---@param drifter table `{ origin, axis, speed }`
---@param time number Seconds since the puzzle opened.
---@return table direction
local function drifterAt(drifter, time)
    return vector.Rotate(drifter.origin, drifter.axis, drifter.speed * time)
end

--- Returns whether a point touches a red spoke's blade trail at a time: the stretch of surface the spoke swept over the last `trail` seconds, narrowing towards its tail.
---@param drifter table
---@param point table
---@param time number
---@param reach number Angle at which the spoke itself touches.
---@param trail number Seconds of sweep the blade covers.
---@return boolean bTouched
local function touchesBlade(drifter, point, time, reach, trail)
    local bladeReach = reach * BLADE_SHARE
    local samples = math.max(1, math.ceil(math.abs(drifter.speed) * trail / ( bladeReach * 0.5 )))

    for sample = 1, math.min(samples, 64) do
        local share = sample / samples

        if ( vector.Angle(point, drifterAt(drifter, time - trail * share)) < bladeReach * ( 1 - share * 0.5 ) ) then
            return true
        end
    end

    return false
end

--- Returns whether a point touches any red spoke, or any spoke's blade trail, at a time.
---@param board table A state or a view: `drifters` and `trail`.
---@param point table
---@param time number
---@param reach number Angle at which a spoke touches.
---@return boolean bTouched
local function touches(board, point, time, reach)
    local trail = board.trail or 0

    for i = 1, #board.drifters do
        local drifter = board.drifters[i]

        if ( vector.Angle(point, drifterAt(drifter, time)) < reach ) then
            return true
        end

        if ( trail > 0 and touchesBlade(drifter, point, time, reach, trail) ) then
            return true
        end
    end

    return false
end

--- Returns whether either blue point, away from its starting place, touches a red spoke at a time.
---@param board table A state or a view: `points`, `starts`, `drifters` and `trail`.
---@param time number
---@param reach number
---@return boolean bTouched
local function anyTouched(board, time, reach)
    for i = 1, 2 do
        local point = board.points[i]
        if ( vector.Angle(point, board.starts[i]) > HOME_RADIUS and touches(board, point, time, reach) ) then
            return true
        end
    end

    return false
end

--- Lays a puzzle out: the key in front, the lock round the sphere from it, and the red spokes, most of them across the straight way between the two and none starting on either point. Every spoke sweeps round the sphere, faster on every tier, and on the harder tiers each drags a blade trail behind it that cuts as the spoke does.
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local start = vector.Normalize({ 1, random:Range(-0.4, 0.4), random:Range(-0.3, 0.3) })
    local turn = vector.Normalize(vector.Cross(start, random:Direction())) or { 0, 0, 1 }
    local lock = vector.Rotate(start, turn, knobs.separation)
    local drifters = {}

    for _ = 1, knobs.drifters do
        local drifter

        for _ = 1, 50 do
            local axis = random:Direction()
            local origin = vector.Normalize(vector.Cross(axis, random:Direction()))

            if ( #drifters < knobs.drifters * BLOCKING_SHARE ) then
                local onWay = vector.Slerp(start, lock, random:Range(0.25, 0.75))

                origin = vector.Rotate(onWay, vector.Cross(turn, onWay), random:Range(-BLOCKING_SPREAD, BLOCKING_SPREAD))
                axis = vector.Normalize(vector.Cross(origin, random:Direction())) or axis
            end

            if ( origin and vector.Angle(origin, start) > knobs.hazard + 0.35 and vector.Angle(origin, lock) > knobs.hazard + 0.35 ) then
                local direction = ( random:Next() < 0.5 ) and -1 or 1
                drifter = { origin = origin, axis = axis, speed = knobs.drift * random:Range(0.7, 1.3) * direction }
                break
            end
        end

        drifters[#drifters + 1] = drifter
    end

    return {
        starts = { start, lock },
        points = { start, lock },
        drifters = drifters,
        trail = knobs.trail,
        hazard = knobs.hazard,
        lockRadius = knobs.lockRadius,
        grab = knobs.grab,
        maxSpeed = knobs.maxSpeed,
        lastTime = 0,
    }
end

--- Carries on after the player stepped away: the time away is not replayed, and the held point is let go.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
    state.held = nil
end

--- Everything in this puzzle is in plain sight, so the client sees the whole layout.
---@param state table
---@return table view
function TYPE:GetView(state)
    return {
        starts = { state.starts[1], state.starts[2] },
        points = { state.points[1], state.points[2] },
        drifters = state.drifters,
        trail = state.trail,
        hazard = state.hazard,
        lockRadius = state.lockRadius,
        grab = state.grab,
        maxSpeed = state.maxSpeed,
    }
end

--- Replays the points from the last known time to a new one, the held point moving to a new place, and returns whether a red spoke touched either on the way.
---@param state table
---@param index number|nil The point that moves, or nil when both sit still.
---@param target table|nil Where it ends up.
---@param time number When it gets there.
---@return boolean bTouched
local function replay(state, index, target, time)
    local span = time - state.lastTime
    local from = index and state.points[index] or nil
    local travel = index and vector.Angle(from, target) or 0
    local steps = math.max(1, math.ceil(span / SAMPLE_INTERVAL), math.ceil(travel / ( state.hazard * 0.5 )))
    local reach = state.hazard - TOUCH_FORGIVENESS
    local board = { points = { state.points[1], state.points[2] }, starts = state.starts, drifters = state.drifters, trail = state.trail }

    for i = 1, math.min(steps, 4000) do
        local share = i / steps

        if ( index ) then
            board.points[index] = vector.Slerp(from, target, share)
        end

        if ( anyTouched(board, state.lastTime + span * share, reach) ) then return true end
    end

    return false
end

--- Sends both points home after a touch.
---@param state table
---@param time number
---@return string status
---@return table update
local function sendHome(state, time)
    state.points = { state.starts[1], state.starts[2] }
    state.held = nil
    state.lastTime = time

    return MARAUTH_PUZZLE_MOVE_MISTAKE, { reset = true }
end

--- Plays one move: `{ "grab", time, index, direction }`, `{ "path", time, direction }`, `{ "drop", time }` or `{ "reset", time }`. A move out of order, too fast or out of reach is refused, which drops the rest of its batch.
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
        local bHome = vector.Angle(state.points[1], state.starts[1]) <= HOME_RADIUS and vector.Angle(state.points[2], state.starts[2]) <= HOME_RADIUS
        if ( !state.held and bHome ) then
            state.lastTime = time
            return MARAUTH_PUZZLE_MOVE_OK
        end

        return sendHome(state, time)
    end

    if ( kind == "drop" ) then
        if ( replay(state, nil, nil, time) ) then return sendHome(state, time) end

        state.held = nil
        state.lastTime = time

        return MARAUTH_PUZZLE_MOVE_OK
    end

    if ( kind == "grab" ) then
        local index = move[3]
        if ( index != 1 and index != 2 ) then return nil end

        local direction = vector.Read(move[4])
        if ( !direction or state.held or vector.Angle(direction, state.points[index]) > state.grab ) then return nil end
        if ( replay(state, nil, nil, time) ) then return sendHome(state, time) end

        state.held = index
        state.lastTime = time

        return MARAUTH_PUZZLE_MOVE_OK
    end

    local direction = vector.Read(move[3])
    if ( kind != "path" or !state.held or !direction ) then return nil end

    local index = state.held
    local span = time - state.lastTime
    local slack = ( span > 0 ) and 0.05 or 0.005
    if ( vector.Angle(state.points[index], direction) > state.maxSpeed * span * 1.25 + slack ) then return nil end
    if ( replay(state, index, direction, time) ) then return sendHome(state, time) end

    state.points[index] = direction
    state.lastTime = time

    if ( vector.Angle(state.points[1], state.points[2]) <= state.lockRadius ) then
        return MARAUTH_PUZZLE_MOVE_SOLVED
    end

    return MARAUTH_PUZZLE_MOVE_OK
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("lock_and_key", TYPE)
    return
end

-- Share of the radius a point's glyph floats at, the glyph's size and the size of a red spoke's tip, in units.
local GLYPH_LIFT = 1.13
local GLYPH_SIZE = 0.85
local TIP_SIZE = 0.3

-- The warning sign over every red spoke: its half height in units and the share of the radius it floats at.
local WARNING_SIZE = 0.42
local WARNING_LIFT = 1.12

-- Share of its strength a piece keeps on the far side of the sphere.
local FAR_SHARE = 0.3

local GLYPHS = { "key", "lock" }

-- Points a blade trail is drawn through.
local BLADE_POINTS = 16

-- From this many red spokes on, each ends in a wall lying on the surface in place of a disc, as the harder lockers show them.
local WALL_COUNT = 8

--- Returns a colour at a share of full strength, dimmed again when its piece is on the far side of the sphere.
---@param frame table
---@param direction table
---@param color Color
---@param share number
---@return Color shaded
local function shaded(frame, direction, color, share)
    local strength = share * ( frame:Facing(direction) > -0.1 and 1 or FAR_SHARE )

    return Color(color.r, color.g, color.b, 255 * math.Clamp(strength, 0, 1))
end

--- Draws the blade trail a red spoke drags over the surface: a tapering red edge with a hot white core, as wide at its head as the stretch it cuts.
---@param view table
---@param frame table
---@param drifter table
---@param color Color
local function drawBlade(view, frame, drifter, color)
    local points = {}

    for sample = 0, BLADE_POINTS do
        points[#points + 1] = frame:ToWorld(drifterAt(drifter, frame.time - view.trail * sample / BLADE_POINTS), 1.01)
    end

    local width = frame.radius * view.hazard * BLADE_SHARE * 2

    frame:Blade(points, width, color)
    frame:Blade(points, width * 0.3, Color(255, 230, 230, color.a))
end

--- Sends both points home on the client the moment it sees a touch, bursts the core red and tells the server.
---@param view table
---@param frame table
local function touchHome(view, frame)
    local direction = view.points[view.held or 1]

    view.points = { view.starts[1], view.starts[2] }
    view.held = nil
    frame:Send({ "reset", frame.time })
    frame:Flash()
    frame:Feedback("reset", { sound = "buttons/combine_button2.wav", direction = direction })
end

--- Returns the point under the cursor, the nearer one when both are in reach.
---@param view table
---@param cursor table
---@return number|nil index
local function pickedPoint(view, cursor)
    local first = vector.Angle(cursor, view.points[1])
    local second = vector.Angle(cursor, view.points[2])
    local index = ( first <= second ) and 1 or 2
    if ( math.min(first, second) > view.grab ) then return nil end

    return index
end

--- Turns the mouse into moves: grab the point under the cursor, drag it no faster than the server allows, sample its path, and drop it on release.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    local time = frame.time

    if ( !view.held ) then
        local hovered = pickedPoint(view, frame.cursor)
        frame:Hover(hovered, hovered and { direction = view.points[hovered] } or nil)
    end

    if ( !view.held and frame.bLeftPressed ) then
        local index = pickedPoint(view, frame.cursor)
        if ( index ) then
            view.held = index
            view.lastSample = time
            view.lastMove = time
            frame:Send({ "grab", time, index, view.points[index] })
            frame:Press("grab", { direction = view.points[index] })
        end
    end

    local index = view.held
    if ( index ) then
        local point = view.points[index]
        local step = view.maxSpeed * math.max(0, time - ( view.lastMove or time ))
        local gap = vector.Angle(point, frame.cursor)

        point = ( gap <= step ) and frame.cursor or vector.Slerp(point, frame.cursor, step / gap)
        view.points[index] = point
        view.lastMove = time

        if ( time - view.lastSample >= SAMPLE_INTERVAL ) then
            view.lastSample = time
            frame:Send({ "path", time, point })
            frame:Input()
        end

        if ( frame.bLeftReleased ) then
            view.held = nil
            frame:Send({ "path", time, point })
            frame:Send({ "drop", time })
            frame:Press("drop", { direction = point })
        end
    end

    if ( anyTouched(view, time, view.hazard) ) then
        touchHome(view, frame)
    end
end

--- Takes the server's word on a touch the client did not see.
---@param view table
---@param update table
---@param frame table
function TYPE:OnUpdate(view, update, frame)
    if ( !update.reset ) then return end

    view.points = { view.starts[1], view.starts[2] }
    view.held = nil
    frame:Flash()
end

--- Draws the two blue points as line-art glyphs on cyan spokes from the core, a key and a lock, brighter while held and joined by an arc once they are close; and each red spoke with the disc at its tip, or a wall lying on the surface on the harder tiers, inside a faint ring as wide as its touch, dragging a tapering blade trail on the harder tiers. The glyphs and the tips differ in shape as well as colour, so nothing rests on hue alone.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local colors = frame.colors
    local bWalls = #view.drifters >= WALL_COUNT

    for index, drifter in ipairs(view.drifters) do
        local direction = drifterAt(drifter, frame.time)
        local grown = frame:Appear(4 + index)
        if ( grown > 0 ) then
            local color = shaded(frame, direction, colors.red, grown)

            if ( grown >= 1 and ( view.trail or 0 ) > 0 ) then
                drawBlade(view, frame, drifter, color)
            end

            frame:DrawSpoke(direction, color, 0.1, 1, grown)

            if ( grown >= 1 and bWalls ) then
                local across = vector.Normalize(vector.Cross(drifter.axis, direction)) or drifter.axis

                frame:DrawArc(vector.Rotate(direction, across, -view.hazard), vector.Rotate(direction, across, view.hazard), color, 1, 0.32)
                frame:DrawRing(direction, view.hazard, shaded(frame, direction, colors.red, 0.16), 18, 0.05)
            elseif ( grown >= 1 ) then
                frame:DrawTip(direction, TIP_SIZE, color, 1)
                frame:DrawRing(direction, view.hazard, shaded(frame, direction, colors.red, 0.22), 18, 0.05)
            end

            if ( grown >= 1 and frame:Facing(direction) > 0.2 ) then
                frame:DrawGlyph(direction, "warning", WARNING_SIZE, shaded(frame, direction, colors.red, 0.9), WARNING_LIFT)
            end
        end
    end

    local gap = vector.Angle(view.points[1], view.points[2])
    if ( gap < view.lockRadius * 4 ) then
        frame:DrawArc(view.points[1], view.points[2], colors.white, 1, 0.16)
    end

    for index = 1, 2 do
        local direction = view.points[index]
        local grown = frame:Appear(index)
        local bHeld = view.held == index
        local color = shaded(frame, direction, bHeld and colors.white or colors.cyan, grown)

        frame:DrawRing(view.starts[index], 0.05, shaded(frame, view.starts[index], colors.ice, grown * 0.5), 10, 0.05)
        frame:DrawSpoke(direction, color, bHeld and 0.26 or 0.18, GLYPH_LIFT - 0.1, grown)

        if ( grown >= 1 ) then
            frame:DrawGlyph(direction, GLYPHS[index], GLYPH_SIZE, shaded(frame, direction, colors.ice, 1), GLYPH_LIFT)
            frame:DrawGlow(direction, bHeld and 1.6 or 0.9, color, 1)
        end
    end
end

marauth.puzzle:RegisterType("lock_and_key", TYPE)
