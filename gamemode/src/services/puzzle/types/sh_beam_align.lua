--- Beam align: turn the emitter and the relays until the beam, carried from relay to relay, touches every goal. Touching an alarm node is a mistake. One pure trace draws the beam and decides every move, on the server and on the client alike.
---@realm shared

local vector = marauth.puzzle.vector

-- Radians between the points the beam is marched through, and one full turn of a heading.
local STEP = 0.02
local TAU = math.pi * 2

-- Radians a second a heading may turn, the lead the server allows a turn and the slack it adds so an honest drag is never refused.
local TURN_RATE = 3
local TURN_GRACE = 1.25
local TURN_FORGIVENESS = 0.05

-- Seconds between two aim moves while a piece is held.
local SAMPLE_INTERVAL = 0.1

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

-- Radians a cursor may sit from a piece and still pick it up.
local PICK_ANGLE = 0.2

-- Radians a goal keeps from the emitter and the relays, a decoy and an alarm node from the beam and the other pieces, and goals from one another.
local PATH_GAP = 0.2
local DECOY_GAP = 0.3
local ALARM_GAP = 0.3
local GOAL_GAP = 0.15

-- Goal radii an alarm node keeps from the solution beam and the goals.
local ALARM_BEAM_SCALE = 3

-- Layouts, placements and scrambles tried before giving up on them.
local LAYOUT_TRIES = 200
local PLACE_TRIES = 200
local SCRAMBLE_TRIES = 50

local TYPE = {}
TYPE.name = "@puzzle.beam_align.name"
TYPE.hint = "@puzzle.beam_align.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "bolt", "amber", "@puzzle.beam_align.legend.emitter" }, { "rotate", "teal", "@puzzle.beam_align.legend.turn" }, { "target", "ice", "@puzzle.beam_align.legend.goal" }, { "warning", "red", "@puzzle.beam_align.legend.alarm" } }

TYPE.tiers = {
    { relays = 0, decoys = 0, goals = 2, alarms = 0, reach = 1.6, relayRadius = 0.1, goalRadius = 0.09 },
    { relays = 1, decoys = 1, goals = 3, alarms = 1, reach = 1.5, relayRadius = 0.1, goalRadius = 0.08 },
    { relays = 2, decoys = 1, goals = 4, alarms = 2, reach = 1.4, relayRadius = 0.1, goalRadius = 0.07 },
    { relays = 3, decoys = 2, goals = 5, alarms = 2, reach = 1.3, relayRadius = 0.1, goalRadius = 0.06 },
}

TYPE.ease = {
    goalRadius = { 0.005, 0.11 },
}

--- Returns the two unit vectors that span the tangent plane at a point, a basis that depends only on the point.
---@param position table
---@return table u
---@return table v
local function tangentBasis(position)
    local helper = math.abs(position[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local u = vector.Normalize(vector.Cross(position, helper))

    return u, vector.Cross(position, u)
end

--- Wraps an angle into [0, 2pi).
---@param angle number
---@return number wrapped
local function wrapAngle(angle)
    local wrapped = angle % TAU
    if ( wrapped >= TAU ) then return 0 end

    return wrapped
end

--- Returns the smallest angle between two headings.
---@param a number
---@param b number
---@return number gap
local function angleGap(a, b)
    local difference = (a - b) % TAU

    return math.min(difference, TAU - difference)
end

--- Returns the unit direction a heading points along at a point.
---@param position table
---@param heading number
---@return table direction
local function headingDirection(position, heading)
    local u, v = tangentBasis(position)
    local cosine = math.cos(heading)
    local sine = math.sin(heading)

    return {
        u[1] * cosine + v[1] * sine,
        u[2] * cosine + v[2] * sine,
        u[3] * cosine + v[3] * sine,
    }
end

--- Returns the axis a beam leaving a point on a heading turns about.
---@param position table
---@param heading number
---@return table axis
local function beamAxis(position, heading)
    return vector.Normalize(vector.Cross(position, headingDirection(position, heading)))
end

--- Returns the point a beam leaving a point on a heading reaches after `distance` radians along its great circle.
---@param position table
---@param heading number
---@param distance number
---@return table point
local function along(position, heading, distance)
    return vector.Rotate(position, beamAxis(position, heading), distance)
end

--- Returns the heading at a point that aims a beam straight at a target, or nil when the target sits on the point.
---@param position table
---@param target table
---@return number|nil heading
local function headingToward(position, target)
    local depth = vector.Dot(target, position)
    local tangent = vector.Normalize({
        target[1] - position[1] * depth,
        target[2] - position[2] * depth,
        target[3] - position[3] * depth,
    })
    if ( !tangent ) then return nil end

    local u, v = tangentBasis(position)
    local heading = math.acos(math.min(1, math.max(-1, vector.Dot(tangent, u))))
    if ( vector.Dot(tangent, v) < 0 ) then heading = TAU - heading end

    return wrapAngle(heading)
end

--- Returns the emitter for index 0, otherwise the relay at that index.
---@param layout table
---@param index integer
---@return table piece
local function pieceAt(layout, index)
    if ( index == 0 ) then return layout.emitter end

    return layout.relays[index]
end

--- Copies a piece down to its position and heading, so a view never shares a table with the state.
---@param piece table
---@return table copy
local function copyPiece(piece)
    return { position = piece.position, heading = piece.heading }
end

--- Copies a list of pieces.
---@param pieces table
---@return table copies
local function copyPieces(pieces)
    local copies = {}
    for index, piece in ipairs(pieces) do
        copies[index] = copyPiece(piece)
    end

    return copies
end

--- Returns the positions of a list of pieces.
---@param pieces table
---@return table positions
local function positionsOf(pieces)
    local positions = {}
    for index, piece in ipairs(pieces) do
        positions[index] = piece.position
    end

    return positions
end

--- Returns whether a point keeps more than `gap` radians from every point in a list.
---@param position table
---@param points table
---@param gap number
---@return boolean bClear
local function clearOf(position, points, gap)
    local cosine = math.cos(gap)
    for _, point in ipairs(points) do
        if ( vector.Dot(position, point) > cosine ) then return false end
    end

    return true
end

--- Returns whether a point keeps clear of every rule, each a list of points and the gap in radians it keeps.
---@param position table
---@param rules table
---@return boolean bClear
local function clearOfAll(position, rules)
    for _, rule in ipairs(rules) do
        if ( !clearOf(position, rule[1], rule[2]) ) then return false end
    end

    return true
end

--- Draws random directions until one keeps clear of every rule, or returns nil once the tries run out.
---@param random table
---@param rules table
---@return table|nil position
local function placeRandom(random, rules)
    for _ = 1, PLACE_TRIES do
        local candidate = random:Direction()
        if ( clearOfAll(candidate, rules) ) then return candidate end
    end

    return nil
end

--- Marks every goal a point lies within `cosine` of, and reports whether it lies within one of an alarm node.
---@param layout table
---@param point table
---@param cosine number
---@param touched table Set of goal indexes, added to in place.
---@return boolean bAlarm
local function touchAt(layout, point, cosine, touched)
    for index = 1, #layout.goals do
        if ( vector.Dot(point, layout.goals[index].position) >= cosine ) then
            touched[index] = true
        end
    end

    for index = 1, #layout.alarms do
        if ( vector.Dot(point, layout.alarms[index].position) >= cosine ) then return true end
    end

    return false
end

--- Returns the first relay the beam has not used yet that a point lies within `cosine` of, or nil.
---@param relays table
---@param used table Set of relay indexes the beam has already stopped at.
---@param point table
---@param cosine number
---@return integer|nil index
local function relayAt(relays, used, point, cosine)
    for index = 1, #relays do
        if ( !used[index] and vector.Dot(point, relays[index].position) >= cosine ) then return index end
    end

    return nil
end

--- Returns whether every goal was touched.
---@param layout table
---@param touched table
---@return boolean bAll
local function allTouched(layout, touched)
    for index = 1, #layout.goals do
        if ( !touched[index] ) then return false end
    end

    return true
end

--- Marches the beam from the emitter in steps, carries it on from each unused relay it reaches with a fresh reach, and returns the polyline it drew, the goals it lit and whether it touched an alarm node.
---@param layout table The emitter, relays, goals, alarms and radii, from a state or a view.
---@return table points Polyline vertices: the emitter, each relay the beam stopped at, and where it ends.
---@return table touched Set of goal indexes the beam passed.
---@return boolean bAlarm Whether the beam passed an alarm node.
local function traceBeam(layout)
    local origin = layout.emitter.position
    local heading = layout.emitter.heading
    local points = { origin }
    local touched = {}
    local used = {}
    local bAlarm = false
    local goalCosine = math.cos(layout.goalRadius)
    local relayCosine = math.cos(layout.relayRadius)

    for _ = 1, #layout.relays + 1 do
        local axis = beamAxis(origin, heading)
        local relayIndex = nil

        for i = 1, math.ceil(layout.reach / STEP) do
            local point = vector.Rotate(origin, axis, math.min(i * STEP, layout.reach))
            if ( touchAt(layout, point, goalCosine, touched) ) then bAlarm = true end

            relayIndex = relayAt(layout.relays, used, point, relayCosine)
            if ( relayIndex ) then break end
        end

        if ( !relayIndex ) then
            points[#points + 1] = vector.Rotate(origin, axis, layout.reach)
            break
        end

        local relay = layout.relays[relayIndex]
        used[relayIndex] = true
        points[#points + 1] = relay.position
        if ( touchAt(layout, relay.position, goalCosine, touched) ) then bAlarm = true end

        origin = relay.position
        heading = relay.heading
    end

    return points, touched, bAlarm
end

--- The beam trace, shared by the server's checks, the client's drawing and the offline tests.
TYPE.Trace = traceBeam

--- Returns points spaced along each arc of a beam's polyline, for keeping decoys and alarm nodes off it.
---@param points table The polyline from the trace.
---@return table samples
local function beamSamples(points)
    local samples = {}
    for index = 1, #points - 1 do
        local from = points[index]
        local to = points[index + 1]
        local count = math.max(1, math.ceil(vector.Angle(from, to) / STEP))
        for i = 0, count do
            samples[#samples + 1] = vector.Slerp(from, to, i / count)
        end
    end

    return samples
end

--- Lays out one attempt: a hidden chain of relays that carries the beam through every goal, decoys and alarm nodes kept clear of it, then the headings scrambled. Returns nil when the attempt cannot be placed or its hidden solution fails to solve.
---@param random table The attempt's generator.
---@param knobs table
---@return table|nil state
local function buildLayout(random, knobs)
    local emitter = {
        position = vector.Normalize({ 1, random:Range(-0.3, 0.3), random:Range(-0.3, 0.3) }),
        heading = random:Range(0, TAU),
    }
    local relays = {}
    local segments = {}
    local origin = emitter

    for _ = 1, knobs.relays do
        local length = random:Range(0.5, 0.9) * knobs.reach
        segments[#segments + 1] = { origin = origin.position, heading = origin.heading, length = length }

        local relay = { position = along(origin.position, origin.heading, length), heading = random:Range(0, TAU) }
        relays[#relays + 1] = relay
        origin = relay
    end

    segments[#segments + 1] = { origin = origin.position, heading = origin.heading, length = knobs.reach }

    local keepClear = positionsOf(relays)
    keepClear[#keepClear + 1] = emitter.position
    local goalPositions = {}

    for _ = 1, knobs.goals do
        local goal = nil
        for _ = 1, PLACE_TRIES do
            local segment = segments[random:Int(1, #segments)]
            local candidate = along(segment.origin, segment.heading, random:Range(PATH_GAP, segment.length - PATH_GAP))
            if ( clearOfAll(candidate, { { keepClear, PATH_GAP }, { goalPositions, GOAL_GAP } }) ) then
                goal = candidate
                break
            end
        end

        if ( !goal ) then return nil end

        goalPositions[#goalPositions + 1] = goal
    end

    local state = {
        emitter = emitter,
        relays = relays,
        goals = {},
        alarms = {},
        reach = knobs.reach,
        relayRadius = knobs.relayRadius,
        goalRadius = knobs.goalRadius,
        lastTime = 0,
    }

    for index, position in ipairs(goalPositions) do
        state.goals[index] = { position = position }
    end

    local samples = beamSamples((traceBeam(state)))

    for _ = 1, knobs.decoys do
        local decoy = placeRandom(random, { { samples, DECOY_GAP }, { positionsOf(relays), DECOY_GAP } })
        if ( !decoy ) then return nil end

        relays[#relays + 1] = { position = decoy, heading = random:Range(0, TAU) }
    end

    local alarmGap = ALARM_BEAM_SCALE * knobs.goalRadius
    for _ = 1, knobs.alarms do
        local alarm = placeRandom(random, {
            { samples, alarmGap },
            { goalPositions, alarmGap },
            { positionsOf(relays), ALARM_GAP },
            { positionsOf(state.alarms), ALARM_GAP },
        })
        if ( !alarm ) then return nil end

        state.alarms[#state.alarms + 1] = { position = alarm }
    end

    random:Shuffle(relays)
    random:Shuffle(state.goals)
    random:Shuffle(state.alarms)

    local _, solutionTouched, bSolutionAlarm = traceBeam(state)
    if ( bSolutionAlarm or !allTouched(state, solutionTouched) ) then return nil end

    for _ = 1, SCRAMBLE_TRIES do
        state.emitter.heading = random:Range(0, TAU)

        for _, relay in ipairs(relays) do
            relay.heading = random:Range(0, TAU)
        end

        local _, scrambled, bScrambledAlarm = traceBeam(state)
        if ( !bScrambledAlarm and !allTouched(state, scrambled) ) then return state end
    end

    return nil
end

--- Lays out a puzzle: a hidden solution first, then the headings scrambled so the beam starts clear of every goal and alarm node. Retries a bounded number of times, then falls back to a layout without relays, decoys or alarms so a device always gets a puzzle.
---@param random table The attempt's generator.
---@param knobs table
---@return table|nil state
function TYPE:Generate(random, knobs)
    for _ = 1, LAYOUT_TRIES do
        local state = buildLayout(random, knobs)
        if ( state ) then return state end
    end

    local plain = table.Copy(knobs)
    plain.relays = 0
    plain.decoys = 0
    plain.alarms = 0

    for _ = 1, LAYOUT_TRIES do
        local state = buildLayout(random, plain)
        if ( state ) then return state end
    end

    return nil
end

--- Carries on after the player stepped away: the time away is not counted against the next move.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
end

--- Returns what the client may see: every piece with its current heading, the goals and the alarm nodes. The hidden solution never leaves the server.
---@param state table
---@return table view
function TYPE:GetView(state)
    return {
        emitter = copyPiece(state.emitter),
        relays = copyPieces(state.relays),
        goals = copyPieces(state.goals),
        alarms = copyPieces(state.alarms),
        reach = state.reach,
        relayRadius = state.relayRadius,
        goalRadius = state.goalRadius,
    }
end

--- Plays one aim move: turns the emitter or a relay to the heading it sends, no faster than a heading may turn, then reports a solve when every goal is touched, or a mistake when the beam newly touches an alarm node.
---@param state table
---@param move table `{ "aim", time, pieceIndex, theta }`, with pieceIndex 0 for the emitter.
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    if ( move[1] != "aim" ) then return nil end

    local time = tonumber(move[2])
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end

    local index = tonumber(move[3])
    if ( !index or index != index or index != math.floor(index) or index < 0 or index > #state.relays ) then return nil end

    local theta = tonumber(move[4])
    if ( !theta or theta != theta or theta == math.huge or theta == -math.huge ) then return nil end

    local piece = pieceAt(state, index)
    local heading = wrapAngle(theta)
    if ( angleGap(piece.heading, heading) > TURN_RATE * ( time - state.lastTime ) * TURN_GRACE + TURN_FORGIVENESS ) then return nil end

    local _, _, bAlarmBefore = traceBeam(state)
    piece.heading = heading
    state.lastTime = time

    local _, touched, bAlarm = traceBeam(state)
    if ( allTouched(state, touched) ) then return MARAUTH_PUZZLE_MOVE_SOLVED end
    if ( bAlarm and !bAlarmBefore ) then return MARAUTH_PUZZLE_MOVE_MISTAKE, { alarm = true } end

    return MARAUTH_PUZZLE_MOVE_OK
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("beam_align", TYPE)
    return
end

-- Seconds the beam flashes after the server counts a mistake.
local MISTAKE_FLASH = 0.5

-- Radians a heading tick reaches from its piece.
local TICK = 0.22

-- Sphere size of the emitter in sphere units, and of a goal as a share of its radius on the sphere.
local EMITTER_SIZE = 0.3
local GOAL_SIZE = 0.7

-- The icon over each piece (a bolt on the emitter, a turn arrow on a relay, a target or a tick on a goal, a warning on an alarm node): its half height as a share of the piece's radius on the sphere, and the share of the sphere's radius it floats at.
local ICON_SHARE = 0.75
local ICON_LIFT = 1.1

local COLOR_EMITTER = Color(255, 255, 255)
local COLOR_EMITTER_FAR = Color(255, 255, 255, 60)
local COLOR_RELAY = Color(40, 110, 255)
local COLOR_RELAY_FAR = Color(40, 110, 255, 60)
local COLOR_GOAL = Color(140, 205, 255)
local COLOR_GOAL_FAR = Color(140, 205, 255, 60)
local COLOR_GOAL_LIT = Color(255, 205, 150)
local COLOR_GOAL_LIT_FAR = Color(255, 205, 150, 60)
local COLOR_ALARM = Color(255, 45, 60)
local COLOR_ALARM_FAR = Color(255, 45, 60, 60)
local COLOR_BEAM = Color(70, 220, 255)
local COLOR_BEAM_MISTAKE = Color(255, 45, 60)


--- Returns the piece under the cursor within the pick angle, the nearest one first, as its index, or nil.
---@param view table
---@param cursor table
---@return integer|nil index
local function pickPiece(view, cursor)
    local bestIndex = nil
    local bestAngle = PICK_ANGLE

    for index = 0, #view.relays do
        local angle = vector.Angle(cursor, pieceAt(view, index).position)
        if ( angle <= bestAngle ) then
            bestIndex = index
            bestAngle = angle
        end
    end

    return bestIndex
end

--- Turns a piece's heading towards a target by at most `maxStep` radians, the short way round.
---@param piece table
---@param target number
---@param maxStep number
local function turnPiece(piece, target, maxStep)
    local gap = (target - piece.heading + math.pi) % TAU - math.pi
    piece.heading = wrapAngle(piece.heading + math.max(-maxStep, math.min(maxStep, gap)))
end

--- Returns the near colour when a point faces the player, otherwise the dimmed far one.
---@param frame table
---@param position table
---@param near Color
---@param far Color
---@return Color color
local function faced(frame, position, near, far)
    if ( frame:Facing(position) > 0 ) then return near end

    return far
end

--- Turns the mouse into aim moves: a press picks the emitter or the relay under the cursor, the held piece turns towards the cursor no faster than the server allows, a sample goes out every tenth of a second and the final heading on release.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    local time = frame.time

    if ( !view.grabbed ) then
        local hovered = pickPiece(view, frame.cursor)
        frame:Hover(hovered, hovered and { direction = pieceAt(view, hovered).position } or nil)
    end

    if ( !view.grabbed and frame.bLeftPressed ) then
        view.grabbed = pickPiece(view, frame.cursor)
        view.lastMove = time
        view.lastSample = time
        if ( view.grabbed ) then frame:Press("grab") end
    end

    if ( !view.grabbed ) then return end

    local piece = pieceAt(view, view.grabbed)
    local target = headingToward(piece.position, frame.cursor)
    if ( target ) then turnPiece(piece, target, TURN_RATE * ( time - view.lastMove )) end
    view.lastMove = time

    if ( frame.bLeftReleased ) then
        frame:Send({ "aim", time, view.grabbed, piece.heading })
        frame:Press("drop")
        view.grabbed = nil

        return
    end

    if ( time - view.lastSample < SAMPLE_INTERVAL ) then return end

    view.lastSample = time
    frame:Send({ "aim", time, view.grabbed, piece.heading })
    frame:Input()
end

--- Shows a mistake the server counted by flashing the beam. The service sounds it.
---@param view table
---@param update table
---@param frame table
function TYPE:OnUpdate(view, update, frame)
    if ( !update.alarm ) then return end

    view.mistakeAt = frame.time
end

--- Draws the beam as arcs, the emitter as a solid point with its heading, the relays as rings with a heading tick, the goals as solid spheres in a double ring (lit once the beam has touched them) and the alarm nodes as crosses in rings. Shapes differ as well as colours.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local points, touched = traceBeam(view)
    local bFlash = frame.time - ( view.mistakeAt or -MISTAKE_FLASH ) < MISTAKE_FLASH
    local beamColor = bFlash and COLOR_BEAM_MISTAKE or COLOR_BEAM

    for index = 1, #points - 1 do
        frame:DrawArc(points[index], points[index + 1], beamColor, 1.01, 0.16)
    end

    for _, alarm in ipairs(view.alarms) do
        local color = faced(frame, alarm.position, COLOR_ALARM, COLOR_ALARM_FAR)
        frame:DrawRing(alarm.position, view.goalRadius, color, 16)
        frame:DrawGlyph(alarm.position, "warning", frame.radius * view.goalRadius * ICON_SHARE, color, ICON_LIFT)
    end

    for index, goal in ipairs(view.goals) do
        local lit = touched[index]
        local color = faced(frame, goal.position, lit and COLOR_GOAL_LIT or COLOR_GOAL, lit and COLOR_GOAL_LIT_FAR or COLOR_GOAL_FAR)
        frame:DrawPoint(goal.position, frame.radius * view.goalRadius * GOAL_SIZE, color, 1.02)
        frame:DrawRing(goal.position, view.goalRadius * 1.6, color, 16)
        frame:DrawRing(goal.position, view.goalRadius * 2.2, color, 16)
        frame:DrawGlyph(goal.position, lit and "check" or "target", frame.radius * view.goalRadius * ICON_SHARE, lit and faced(frame, goal.position, frame.colors.green, COLOR_GOAL_LIT_FAR) or color, ICON_LIFT)
    end

    for index, relay in ipairs(view.relays) do
        local color = faced(frame, relay.position, COLOR_RELAY, COLOR_RELAY_FAR)
        frame:DrawRing(relay.position, view.relayRadius, color, 16)
        frame:DrawArc(relay.position, along(relay.position, relay.heading, TICK), color)

        if ( view.grabbed == index or frame:Facing(relay.position) > 0 ) then
            frame:DrawGlyph(relay.position, "rotate", frame.radius * view.relayRadius * ICON_SHARE, faced(frame, relay.position, frame.colors.teal, COLOR_RELAY_FAR), ICON_LIFT)
        end
    end

    local emitter = view.emitter
    local emitterColor = faced(frame, emitter.position, COLOR_EMITTER, COLOR_EMITTER_FAR)
    frame:DrawPoint(emitter.position, EMITTER_SIZE, emitterColor, 1.02)
    frame:DrawArc(emitter.position, along(emitter.position, emitter.heading, TICK), emitterColor)
    frame:DrawGlyph(emitter.position, "bolt", frame.radius * view.relayRadius * ICON_SHARE, faced(frame, emitter.position, frame.colors.amber, COLOR_EMITTER_FAR), ICON_LIFT)
end

marauth.puzzle:RegisterType("beam_align", TYPE)
