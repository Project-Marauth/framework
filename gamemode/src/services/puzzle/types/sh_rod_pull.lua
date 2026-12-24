--- Rod pull: rods stand out of the sphere and a pulse runs over them in a sequence. Pull the rods in the same order; a wrong pull plays the sequence again from that moment.
---@realm shared

local vector = marauth.puzzle.vector

-- Radii from the centre where a rod's foot sits, where its knob stands, and where a pulled rod's knob stands.
local ROD_FOOT = 1.0
local ROD_TIP = 1.35
local ROD_PULLED_TIP = 1.1

-- Rods stand in a cap round +X this many radians from the centre, and keep this far apart.
local ROD_CAP = 1.2
local ROD_SPACING = 0.35

-- Share of a pulse's gap during which its rod glows.
local GLOW_SHARE = 0.6

-- Seconds after a wrong pull, or after a resume, before the sequence starts again.
local REPLAY_DELAY = 0.5

-- Seconds after the puzzle opens before the first pulse.
local SHOW_START = 1.0

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

-- Radians from a rod a cursor may be and still pick it.
local PICK_ANGLE = 0.2

-- The knob at each rod's tip, the halo round a glowing foot, and the glyph under the foot: a row of ticks spaced and sized by these, dropped below the foot.
local KNOB_SIZE = 0.3
local HALO_ANGLE = 0.1
local GLYPH_DROP = 0.12
local GLYPH_SPACING = 0.05
local GLYPH_HALF = 0.035

-- Half height in units of the icon in the core: an eye while the pulses play, then an arrow while the rods wait to be pulled.
local WATCH_ICON_SIZE = 0.75

local COLOR_ROD = Color(70, 220, 255)
local COLOR_ROD_FAR = Color(70, 220, 255, 70)
local COLOR_LIT = Color(255, 255, 255)
local COLOR_GLYPH = Color(150, 210, 235, 170)
local COLOR_GLYPH_FAR = Color(150, 210, 235, 60)

local SOUND_PULL = "buttons/button14.wav"

local TYPE = {}
TYPE.name = "@puzzle.rod_pull.name"
TYPE.hint = "@puzzle.rod_pull.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "eye", "white", "@puzzle.rod_pull.legend.watch" }, { "arrow", "teal", "@puzzle.rod_pull.legend.pull" } }

TYPE.tiers = {
    { rods = 4, length = 3, gap = 0.8 },
    { rods = 5, length = 4, gap = 0.7 },
    { rods = 6, length = 5, gap = 0.6 },
    { rods = 7, length = 6, gap = 0.5 },
}

TYPE.ease = {
    gap = { 0.05, 1.0 },
}

--- Returns a random direction in the cap round +X, spread evenly over its area.
---@param random table
---@return table direction
local function capDirection(random)
    local z = random:Range(math.cos(ROD_CAP), 1)
    local radius = math.sqrt(math.max(0, 1 - z * z))
    local angle = random:Range(0, math.pi * 2)

    return { z, radius * math.cos(angle), radius * math.sin(angle) }
end

--- Returns whether a direction keeps the spacing from every rod placed so far.
---@param rods table
---@param direction table
---@return boolean bClear
local function isClear(rods, direction)
    for i = 1, #rods do
        if ( vector.Angle(rods[i], direction) < ROD_SPACING ) then return false end
    end

    return true
end

--- Places a rod in the cap clear of the rods already placed, trying a few hundred times; if none is clear the last try is kept, so generation never fails.
---@param random table
---@param rods table
---@return table direction
local function placeRod(random, rods)
    local direction

    for _ = 1, 500 do
        direction = capDirection(random)
        if ( isClear(rods, direction) ) then break end
    end

    return direction
end

--- Lays out the pulses: the first on any rod, each after it on a rod other than the one before, so no rod pulses twice in a row.
---@param random table
---@param count integer Rods to choose from.
---@param length integer Pulses in the sequence.
---@return table sequence Rod indices in pulse order.
local function pulseSequence(random, count, length)
    local sequence = { random:Int(1, count) }

    for i = 2, length do
        local pick = random:Int(1, count - 1)
        if ( pick >= sequence[i - 1] ) then
            pick = pick + 1
        end

        sequence[i] = pick
    end

    return sequence
end

--- Returns when the last pulse has finished glowing, which is the first moment a pull may be taken.
---@param view table Anything holding `showFrom`, `gap` and `sequence`.
---@return number time Seconds since the puzzle opened.
local function showEnd(view)
    return view.showFrom + ( #view.sequence - 1 + GLOW_SHARE ) * view.gap
end

--- Returns the rod glowing at a time, or nil while no pulse is lit: pulse i lights during the first share of its gap.
---@param view table
---@param time number Seconds since the puzzle opened.
---@return integer|nil rod
local function glowAt(view, time)
    local offset = time - view.showFrom
    if ( offset < 0 ) then return nil end

    local step = math.floor(offset / view.gap) + 1
    if ( step > #view.sequence ) then return nil end
    if ( offset - ( step - 1 ) * view.gap >= view.gap * GLOW_SHARE ) then return nil end

    return view.sequence[step]
end

--- Lays out the rods in the cap and the pulse sequence over them, with the first pulse after a moment.
---@realm shared
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local rods = {}

    for _ = 1, knobs.rods do
        rods[#rods + 1] = placeRod(random, rods)
    end

    return {
        rods = rods,
        sequence = pulseSequence(random, #rods, knobs.length),
        gap = knobs.gap,
        showFrom = SHOW_START,
        progress = 0,
        lastTime = 0,
    }
end

--- Plays the sequence again from when the player comes back, with no progress kept.
---@realm shared
---@param state table
---@param elapsed number Seconds since the puzzle first opened.
function TYPE:OnResume(state, elapsed)
    state.showFrom = elapsed + REPLAY_DELAY
    state.progress = 0
    state.lastTime = elapsed
end

--- The pulses play to everyone, so the client gets the rods and the whole sequence; the server refuses a pull until the last pulse has finished showing.
---@realm shared
---@param state table
---@return table view
function TYPE:GetView(state)
    return {
        rods = state.rods,
        sequence = state.sequence,
        gap = state.gap,
        showFrom = state.showFrom,
        progress = state.progress,
    }
end

--- Checks one pull: the rod must be the next in the sequence and taken once the last pulse has finished showing. A wrong rod sends the sequence round again from that time.
---@realm shared
---@param state table
---@param move table `{ "pull", time, rodIndex }`
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    local time = tonumber(move[2])
    if ( move[1] != "pull" ) then return nil end
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end

    local rod = move[3]
    if ( !isnumber(rod) or rod != math.floor(rod) or rod < 1 or rod > #state.rods ) then return nil end
    if ( time < showEnd(state) or state.progress >= #state.sequence ) then return nil end

    if ( rod != state.sequence[state.progress + 1] ) then
        state.progress = 0
        state.showFrom = time + REPLAY_DELAY
        state.lastTime = time

        return MARAUTH_PUZZLE_MOVE_MISTAKE, { replay = time }
    end

    state.progress = state.progress + 1
    state.lastTime = time

    if ( state.progress == #state.sequence ) then
        return MARAUTH_PUZZLE_MOVE_SOLVED
    end

    return MARAUTH_PUZZLE_MOVE_OK, { step = state.progress }
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("rod_pull", TYPE)
    return
end

--- Returns the two tangents at a rod's foot: across the glyph row, and along the ticks, which runs down the sphere from the foot.
---@param direction table
---@return table across
---@return table along
local function footTangents(direction)
    local helper = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local across = vector.Normalize(vector.Cross(direction, helper))
    local along = vector.Cross(direction, across)

    return across, along
end

--- Returns a point moved `amount` along a tangent from a point on the sphere, brought back to the surface.
---@param point table
---@param tangent table
---@param amount number
---@return table point
local function offsetOnSphere(point, tangent, amount)
    return vector.Normalize({
        point[1] + tangent[1] * amount,
        point[2] + tangent[2] * amount,
        point[3] + tangent[3] * amount,
    })
end

--- Draws the glyph under a rod's foot: `count` short ticks in a row, so each rod is told apart by how many it has.
---@param frame table
---@param direction table
---@param count integer
---@param color Color
local function drawGlyph(frame, direction, count, color)
    local across, along = footTangents(direction)
    local row = offsetOnSphere(direction, along, GLYPH_DROP)

    for tick = 1, count do
        local centre = offsetOnSphere(row, across, ( tick - ( count + 1 ) * 0.5 ) * GLYPH_SPACING)
        frame:DrawArc(offsetOnSphere(centre, along, -GLYPH_HALF), offsetOnSphere(centre, along, GLYPH_HALF), color)
    end
end

--- Draws one rod as a glowing beam from its foot to its knob, shorter while it is pulled, with its glyph under the foot and a halo round the foot while it glows.
---@param frame table
---@param direction table
---@param index integer The rod's number, which is also its count of ticks.
---@param bLit boolean
---@param bPulled boolean
local function drawRod(frame, direction, index, bLit, bPulled)
    local bFront = frame:Facing(direction) > 0
    local color = bFront and COLOR_ROD or COLOR_ROD_FAR
    local tip = bPulled and ROD_PULLED_TIP or ROD_TIP

    if ( bLit ) then
        color = COLOR_LIT
    end

    frame:Beam(frame:ToWorld(direction, ROD_FOOT), frame:ToWorld(direction, tip), bLit and 0.24 or 0.14, color)
    frame:DrawPoint(direction, KNOB_SIZE, color, tip)
    drawGlyph(frame, direction, index, bFront and COLOR_GLYPH or COLOR_GLYPH_FAR)

    if ( bLit ) then
        frame:DrawRing(direction, HALO_ANGLE, COLOR_LIT, 16)
    end
end

--- Returns the rods pulled so far this run, keyed by rod index.
---@param view table
---@return table pulled
local function pulledRods(view)
    local pulled = {}

    for step = 1, view.progress do
        pulled[view.sequence[step]] = true
    end

    return pulled
end

--- Returns the rod the cursor is over: the nearest one within the pick angle, or nil.
---@param rods table
---@param cursor table
---@return integer|nil rod
local function pickRod(rods, cursor)
    local picked
    local pickedAngle = PICK_ANGLE

    for i = 1, #rods do
        local angle = vector.Angle(rods[i], cursor)
        if ( angle <= pickedAngle ) then
            picked = i
            pickedAngle = angle
        end
    end

    return picked
end

--- Turns a click on a rod into a pull, once the last pulse has finished showing.
---@realm client
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    if ( frame.time < showEnd(view) ) then return end

    local rod = pickRod(view.rods, frame.cursor)
    frame:Hover(rod, rod and { direction = view.rods[rod] } or nil)

    if ( !frame.bLeftPressed or !rod ) then return end

    frame:Send({ "pull", frame.time, rod })
    frame:Press("set", { sound = SOUND_PULL, direction = view.rods[rod] })
end

--- Applies the server's answer: a right pull moves the progress on, and a wrong one clears it and starts the sequence again.
---@realm client
---@param view table
---@param update table
function TYPE:OnUpdate(view, update, frame)
    if ( isnumber(update.step) ) then
        view.progress = update.step
        frame:Feedback("progress", { count = update.step, total = #view.sequence })
    end

    if ( isnumber(update.replay) ) then
        view.showFrom = update.replay + REPLAY_DELAY
        view.progress = 0
        frame:Feedback("reveal")
    end
end

--- Draws every rod with its knob and glyph, lights the rod glowing now and draws the pulled rods short.
---@realm client
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local glowing = glowAt(view, frame.time)
    local pulled = pulledRods(view)

    for i = 1, #view.rods do
        drawRod(frame, view.rods[i], i, glowing == i, pulled[i] == true)
    end

    local bWatching = frame.time < showEnd(view)
    frame:Icon(frame.center, bWatching and "eye" or "arrow", WATCH_ICON_SIZE, bWatching and frame.colors.white or frame.colors.teal)
end

marauth.puzzle:RegisterType("rod_pull", TYPE)
