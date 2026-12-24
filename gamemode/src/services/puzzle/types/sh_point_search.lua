--- Point search: sweep the cursor over the sphere and read the signal, which climbs as the cursor nears a hidden point. Decoys echo too, but never as loud as a real point. Mark each hidden point with a click; a click that finds none is a mistake.
---@realm shared

local vector = marauth.puzzle.vector

-- Seconds the server accepts between two probes, and the gap the client keeps between two probes.
local PROBE_GAP = 0.08
local PROBE_INTERVAL = 0.1

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

-- Radians two hidden points keep apart, and radians a decoy keeps from every hidden point and from the other decoys.
local HIDDEN_SPACING = 0.6
local DECOY_SPACING = 0.4

-- The strongest signal level, reached on the point itself.
local SIGNAL_TOP = 8

-- Tries a direction gets when a layout places it before giving up on that spot.
local PLACE_ATTEMPTS = 400

-- Radians the cursor must move before it counts as moved, and the pulse ring's size at level 0 and how much each level adds.
local MOVE_EPSILON = 0.002
local PULSE_BASE = 0.05
local PULSE_STEP = 0.012

-- Seconds a miss cross stays on the sphere, and the blip rhythm: a blip every BLIP_BASE - level * BLIP_STEP seconds.
local MISS_FADE = 2
local BLIP_BASE = 0.6
local BLIP_STEP = 0.06

local SOUND_BLIP = "buttons/blip1.wav"
local SOUND_FOUND = "buttons/button14.wav"

-- The tick over a found point and the cross over a miss: half height in units, and the share of the radius the tick floats at.
local ICON_SIZE = 0.4
local ICON_LIFT = 1.1

local COLOR_FOUND = Color(70, 220, 255)
local COLOR_FOUND_FAR = Color(70, 220, 255, 60)

local TYPE = {}
TYPE.name = "@puzzle.point_search.name"
TYPE.hint = "@puzzle.point_search.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "eye", "ice", "@puzzle.point_search.legend.follow" }, { "check", "green", "@puzzle.point_search.legend.found" }, { "cross", "red", "@puzzle.point_search.legend.miss" } }

TYPE.tiers = {
    { points = 2, decoys = 0, findRadius = 0.16, range = 1.0, decoyStrength = 0.6 },
    { points = 3, decoys = 1, findRadius = 0.14, range = 1.0, decoyStrength = 0.65 },
    { points = 4, decoys = 2, findRadius = 0.12, range = 1.0, decoyStrength = 0.7 },
    { points = 5, decoys = 3, findRadius = 0.1, range = 1.0, decoyStrength = 0.75 },
}

TYPE.ease = {
    findRadius = { 0.01, 0.2 },
}

--- Returns the echo one hidden point gives at an angle: the full signal on the point, falling linearly to nothing at `range` radians.
---@param angle number Radians from the point.
---@param range number Radians at which the echo is gone.
---@return number echo
local function echo(angle, range)
    return math.Clamp(SIGNAL_TOP * ( 1 - angle / range ), 0, SIGNAL_TOP)
end

--- Returns whether a direction is at least `spacing` radians from every direction in `list`.
---@param direction table
---@param list table
---@param spacing number
---@return boolean bFar
local function isFarFrom(direction, list, spacing)
    for i = 1, #list do
        if ( vector.Angle(direction, list[i]) < spacing ) then return false end
    end

    return true
end

--- Places up to `count` directions spread over the sphere, each at least `spacing` radians from the others placed and `avoidSpacing` from every direction in `avoid`.
---@param random table The attempt's generator.
---@param count number
---@param spacing number
---@param avoid table
---@param avoidSpacing number
---@return table placed
local function placeDirections(random, count, spacing, avoid, avoidSpacing)
    local placed = {}

    for _ = 1, count do
        for _ = 1, PLACE_ATTEMPTS do
            local direction = random:Direction()
            if ( isFarFrom(direction, placed, spacing) and isFarFrom(direction, avoid, avoidSpacing) ) then
                placed[#placed + 1] = direction
                break
            end
        end
    end

    return placed
end

--- Returns the signal a probe reads: the strongest echo of an unfound hidden point or a decoy, floored to a whole level.
---@param state table
---@param direction table
---@return integer level
local function signalAt(state, direction)
    local strongest = 0

    for i = 1, #state.hidden do
        if ( !state.found[i] ) then
            strongest = math.max(strongest, echo(vector.Angle(direction, state.hidden[i]), state.range))
        end
    end

    for i = 1, #state.decoys do
        strongest = math.max(strongest, state.decoyStrength * echo(vector.Angle(direction, state.decoys[i]), state.range))
    end

    return math.floor(math.Clamp(strongest, 0, SIGNAL_TOP))
end

--- Returns the index of the unfound hidden point a click lands within reach of, or nil when it lands on none.
---@param state table
---@param direction table
---@return integer|nil index
local function pointUnder(state, direction)
    local best = nil
    local bestAngle = math.huge

    for i = 1, #state.hidden do
        if ( !state.found[i] ) then
            local angle = vector.Angle(direction, state.hidden[i])
            if ( angle < bestAngle ) then
                best = i
                bestAngle = angle
            end
        end
    end

    if ( !best or bestAngle > state.findRadius ) then return nil end

    return best
end

--- Answers a probe with the signal under the cursor, unless it comes too soon after the last probe.
---@param state table
---@param direction table
---@param time number
---@return string|nil status
---@return table|nil update
local function answerProbe(state, direction, time)
    if ( time - state.lastProbe < PROBE_GAP ) then return nil end

    state.lastTime = time
    state.lastProbe = time

    return MARAUTH_PUZZLE_MOVE_OK, { signal = signalAt(state, direction) }
end

--- Answers a click: a hit finds its hidden point, the last one solves the puzzle, and anything else is a miss.
---@param state table
---@param direction table
---@param time number
---@return string status
---@return table update
local function answerMark(state, direction, time)
    state.lastTime = time

    local index = pointUnder(state, direction)
    if ( !index ) then return MARAUTH_PUZZLE_MOVE_MISTAKE, { miss = direction } end

    state.found[index] = true
    state.foundCount = state.foundCount + 1

    local update = { found = index, direction = state.hidden[index] }
    if ( state.foundCount >= #state.hidden ) then return MARAUTH_PUZZLE_MOVE_SOLVED, update end

    return MARAUTH_PUZZLE_MOVE_OK, update
end

--- Lays out the hidden points spread over the sphere, then the decoys clear of every hidden point.
---@realm shared
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local hidden = placeDirections(random, knobs.points, HIDDEN_SPACING, {}, 0)
    local decoys = placeDirections(random, knobs.decoys, DECOY_SPACING, hidden, DECOY_SPACING)

    return {
        hidden = hidden,
        decoys = decoys,
        found = {},
        foundCount = 0,
        range = knobs.range,
        findRadius = knobs.findRadius,
        decoyStrength = knobs.decoyStrength,
        lastTime = 0,
        lastProbe = -1,
    }
end

--- Shows only the counts and the hidden points already found, so every other position stays out of the view.
---@param state table
---@return table view
function TYPE:GetView(state)
    local found = {}

    for i = 1, #state.hidden do
        if ( state.found[i] ) then
            found[#found + 1] = { index = i, direction = state.hidden[i] }
        end
    end

    return {
        points = #state.hidden,
        decoys = #state.decoys,
        found = found,
    }
end

--- Plays one move: `{ "probe", time, direction }` reads the signal under the cursor, `{ "mark", time, direction }` clicks. A move out of order, too far ahead or behind, sent sooner after the last probe than a probe may follow, or with a bad direction is refused, which drops the rest of its batch.
---@param state table
---@param move table
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    local kind = move[1]
    local time = tonumber(move[2])
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end

    local direction = vector.Read(move[3])
    if ( !direction ) then return nil end

    if ( kind == "probe" ) then return answerProbe(state, direction, time) end
    if ( kind == "mark" ) then return answerMark(state, direction, time) end

    return nil
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("point_search", TYPE)
    return
end

--- Returns a copy of a direction, so a queued move keeps the cursor as it was when it was sent.
---@param direction table
---@return table copy
local function copyDirection(direction)
    return { direction[1], direction[2], direction[3] }
end

--- Drops the miss crosses that have faded out.
---@param view table
---@param time number
local function pruneMisses(view, time)
    if ( !view.misses ) then return end

    local kept = {}
    for _, miss in ipairs(view.misses) do
        if ( time - miss.time < MISS_FADE ) then
            kept[#kept + 1] = miss
        end
    end

    view.misses = kept
end

--- Sweeps the probes: sends one while the cursor moves and once more when it settles, sends the signal blip as feedback at the level's rhythm and sends a mark on each left click.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    local time = frame.time

    if ( frame.bLeftPressed ) then
        frame:Send({ "mark", time, copyDirection(frame.cursor) })
        frame:Press("set", { direction = copyDirection(frame.cursor) })
    end

    view.probeFrom = view.probeFrom or copyDirection(frame.cursor)
    view.lastProbe = view.lastProbe or -1

    if ( time - view.lastProbe >= PROBE_INTERVAL and vector.Angle(frame.cursor, view.probeFrom) > MOVE_EPSILON ) then
        view.probeFrom = copyDirection(frame.cursor)
        view.lastProbe = time
        frame:Send({ "probe", time, copyDirection(frame.cursor) })
        frame:Input()
    end

    local level = view.level or 0
    view.lastBlip = view.lastBlip or -1

    if ( level > 0 and time - view.lastBlip >= BLIP_BASE - level * BLIP_STEP ) then
        view.lastBlip = time
        frame:Feedback("signal", { sound = SOUND_BLIP, pitch = 60 + level * 15, level = level, direction = copyDirection(frame.cursor) })
    end

    pruneMisses(view, time)
end

--- Keeps the last signal level for the blip, lists a found point for the sphere and a miss for its cross. A find goes out as progress feedback; the service sounds a miss as a mistake.
---@param view table
---@param update table
---@param frame table
function TYPE:OnUpdate(view, update, frame)
    if ( isnumber(update.signal) ) then
        view.level = update.signal
    end

    if ( update.found ) then
        view.found[#view.found + 1] = { index = update.found, direction = update.direction }
        frame:Feedback("progress", { sound = SOUND_FOUND, count = #view.found, total = view.points, direction = update.direction })
    end

    if ( update.miss ) then
        view.misses = view.misses or {}
        view.misses[#view.misses + 1] = { direction = update.miss, time = frame.time }
    end
end

--- Draws the found points as glowing dots with a double ring on a spoke from the core, the misses as crosses fading over two seconds, and a pulse ring round the cursor sized by the signal level.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    for _, piece in ipairs(view.found) do
        local color = frame:Facing(piece.direction) > 0 and COLOR_FOUND or COLOR_FOUND_FAR
        frame:DrawPoint(piece.direction, 0.2, color, 1.02)
        frame:DrawRing(piece.direction, 0.1, color, 18)
        frame:DrawRing(piece.direction, 0.16, color, 18)
        frame:DrawSpoke(piece.direction, color, 0.12)

        if ( frame:Facing(piece.direction) > 0 ) then
            frame:DrawGlyph(piece.direction, "check", ICON_SIZE, frame.colors.green, ICON_LIFT)
        end
    end

    for _, miss in ipairs(view.misses or {}) do
        local alpha = 255 * ( 1 - ( frame.time - miss.time ) / MISS_FADE )
        if ( frame:Facing(miss.direction) <= 0 ) then alpha = alpha * 0.25 end
        frame:DrawGlyph(miss.direction, "cross", ICON_SIZE, Color(255, 110, 90, math.floor(math.Clamp(alpha, 0, 255))), 1.02)
    end

    local level = view.level or 0
    local period = BLIP_BASE - level * BLIP_STEP
    local phase = ( frame.time % period ) / period
    local size = ( PULSE_BASE + level * PULSE_STEP ) * ( 1 + phase * 0.5 )

    frame:DrawRing(frame.cursor, size, Color(190, 230, 255, math.floor(255 * ( 1 - phase ))), 24)
end

marauth.puzzle:RegisterType("point_search", TYPE)
