--- Colour memory, after the Combine heavy door's hologram: coloured nodes sit on the sphere in pairs, one of each pair on either side of a barrier round its middle. The colours stay on show until the player takes hold of a node, and then go blank. Join each node to its partner from memory by dragging from one to the other. A wrong join is a mistake and shows the colours again. The colours travel in the view, so the honest client draws them only during a reveal.
---@realm shared

local vector = marauth.puzzle.vector

-- Smallest angle, in radians, between any two nodes on the sphere.
local MIN_SPACING = 0.5

-- How far a node keeps from the barrier, and from the pole of its half, as a height on the unit sphere.
local HALF_MIN = 0.22
local HALF_MAX = 0.9

-- Tries a node gets to land clear of the others before the last try stands.
local PLACE_ATTEMPTS = 200

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

local TYPE = {}
TYPE.name = "@puzzle.colour_memory.name"
TYPE.hint = "@puzzle.colour_memory.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "eye", "white", "@puzzle.colour_memory.legend.remember" }, { "node", "ice", "@puzzle.colour_memory.legend.join" } }
TYPE.shell = "rings"

-- `studyTime` is the least time the colours stay up after a reveal before a grab may hide them, so a stray click never wastes one.
TYPE.tiers = {
    { pairs = 2, studyTime = 0.8 },
    { pairs = 3, studyTime = 0.8 },
    { pairs = 4, studyTime = 0.6 },
    { pairs = 5, studyTime = 0.5 },
}

--- Reads a whole number from a client payload, between `low` and `high` inclusive, or nil.
---@param value any
---@param low number
---@param high number
---@return number|nil index
local function readIndex(value, low, high)
    local index = tonumber(value)
    if ( !index or index != index or index != math.floor(index) ) then return nil end
    if ( index < low or index > high ) then return nil end

    return index
end

--- Returns whether a direction keeps `MIN_SPACING` from every direction in a list.
---@param direction table
---@param others table
---@return boolean bSpaced
local function isSpaced(direction, others)
    for i = 1, #others do
        if ( vector.Angle(direction, others[i]) < MIN_SPACING ) then return false end
    end

    return true
end

--- Picks a direction on one side of the barrier, clear of every node already placed; after enough tries the last candidate stands.
---@param random table
---@param nodes table The directions placed so far.
---@param side number 1 for the upper half, -1 for the lower.
---@return table direction
local function placeNode(random, nodes, side)
    local direction

    for _ = 1, PLACE_ATTEMPTS do
        local height = random:Range(HALF_MIN, HALF_MAX)
        local angle = random:Range(0, math.pi * 2)
        local radius = math.sqrt(1 - height * height)

        direction = { math.cos(angle) * radius, math.sin(angle) * radius, height * side }

        if ( isSpaced(direction, nodes) ) then break end
    end

    return direction
end

--- Returns whether every node has been joined to its partner.
---@param joined table
---@return boolean bComplete
local function isComplete(joined)
    for i = 1, #joined do
        if ( !joined[i] ) then return false end
    end

    return true
end

--- Lays a puzzle out: each colour's two nodes on either side of the barrier, in a shuffled order so a node's place in the list gives nothing away, and the first reveal.
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local nodes = {}
    local colours = {}
    local order = {}

    for colour = 1, knobs.pairs do
        for side = 1, -1, -2 do
            nodes[#nodes + 1] = placeNode(random, nodes, side)
            colours[#colours + 1] = colour
            order[#order + 1] = #order + 1
        end
    end

    random:Shuffle(order)

    local state = { nodes = {}, colours = {}, joined = {}, pairs = knobs.pairs, studyTime = knobs.studyTime, revealUntil = knobs.studyTime, lastTime = 0 }

    for i, from in ipairs(order) do
        state.nodes[i] = nodes[from]
        state.colours[i] = colours[from]
        state.joined[i] = false
    end

    return state
end

--- Carries on after the player stepped away: the time away is not replayed.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
end

--- Shows the colours, since the client draws them for each reveal, with the joins made so far and the time the reveal ends.
---@param state table
---@return table view
function TYPE:GetView(state)
    return {
        nodes = table.Copy(state.nodes),
        colours = table.Copy(state.colours),
        joined = table.Copy(state.joined),
        studyTime = state.studyTime,
        revealUntil = state.revealUntil,
    }
end

--- Plays one move, `{ "join", time, nodeA, nodeB }`: two nodes of one colour are joined for good, and the last join solves the puzzle. Two nodes of different colours are a mistake that shows the colours again. A move out of order, before the colours have been up for the study time, or naming a joined node is refused.
---@param state table
---@param move table
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    local time = tonumber(move[2])
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end
    if ( move[1] != "join" or time < state.revealUntil ) then return nil end

    local first = readIndex(move[3], 1, #state.nodes)
    local second = readIndex(move[4], 1, #state.nodes)
    if ( !first or !second or first == second or state.joined[first] or state.joined[second] ) then return nil end

    state.lastTime = time

    if ( state.colours[first] != state.colours[second] ) then
        state.revealUntil = time + state.studyTime

        return MARAUTH_PUZZLE_MOVE_MISTAKE, { reveal = time }
    end

    state.joined[first] = true
    state.joined[second] = true

    if ( isComplete(state.joined) ) then return MARAUTH_PUZZLE_MOVE_SOLVED end

    return MARAUTH_PUZZLE_MOVE_OK, { joined = { first, second } }
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("colour_memory", TYPE)
    return
end

-- Angle, in radians, from a node's centre to its rim and to the edge of the shape inside it, and the size in units of a solid dot.
local RIM_ANGLE = 0.15
local PIECE_ANGLE = 0.09
local DOT_SIZE = 0.28

-- How far round a node the cursor may be and still pick it, in radians.
local PICK_ANGLE = 0.2

-- Share of its strength a colour keeps on the far side of the sphere.
local FAR_SHARE = 0.3

-- Share of the radius the barrier is drawn at, and its width in units.
local BARRIER_LIFT = 1.07
local BARRIER_WIDTH = 0.7

local SOUND_CLICK = "buttons/combine_button2.wav"

local COLOR_BLANK = Color(190, 215, 235)
local COLOR_BARRIER = Color(170, 190, 205)

--- Returns the point `angle` radians from a direction, turned `azimuth` radians round it.
---@param direction table
---@param angle number
---@param azimuth number
---@return table point
local function cornerAt(direction, angle, azimuth)
    local helper = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local axis = vector.Normalize(vector.Cross(direction, helper))
    local edge = vector.Rotate(direction, axis, angle)

    return vector.Rotate(edge, direction, azimuth)
end

--- Draws a closed polygon of arcs round a direction.
---@param frame table
---@param direction table
---@param sides number
---@param offset number Radians the first corner is turned round the direction.
---@param color Color
local function drawPolygon(frame, direction, sides, offset, color)
    local corners = {}

    for i = 1, sides do
        corners[i] = cornerAt(direction, PIECE_ANGLE, offset + ( i - 1 ) / sides * math.pi * 2)
    end

    for i = 1, sides do
        frame:DrawArc(corners[i], corners[( i % sides ) + 1], color, 1.02, 0.07)
    end
end

--- Draws a solid dot in the node.
---@param frame table
---@param direction table
---@param color Color
local function drawDot(frame, direction, color)
    frame:DrawPoint(direction, DOT_SIZE, color, 1.02)
end

--- Draws a small ring in the node.
---@param frame table
---@param direction table
---@param color Color
local function drawHoop(frame, direction, color)
    frame:DrawRing(direction, PIECE_ANGLE * 0.6, color, 12, 0.07, 1.02)
end

--- Draws a cross in the node.
---@param frame table
---@param direction table
---@param color Color
local function drawCross(frame, direction, color)
    frame:DrawCross(direction, PIECE_ANGLE, color)
end

--- Draws a triangle in the node.
---@param frame table
---@param direction table
---@param color Color
local function drawTriangle(frame, direction, color)
    drawPolygon(frame, direction, 3, 0, color)
end

--- Draws a square in the node.
---@param frame table
---@param direction table
---@param color Color
local function drawSquare(frame, direction, color)
    drawPolygon(frame, direction, 4, math.pi / 4, color)
end

-- The door's colours, each paired with its own shape so nothing rests on hue alone.
local PIECES = {
    { color = Color(255, 60, 50), draw = drawCross },
    { color = Color(120, 235, 110), draw = drawSquare },
    { color = Color(70, 120, 255), draw = drawDot },
    { color = Color(255, 200, 50), draw = drawTriangle },
    { color = Color(200, 110, 255), draw = drawHoop },
}

--- Returns a colour at a share of full strength, dimmed again when its node sits on the far side of the sphere.
---@param frame table
---@param direction table
---@param color Color
---@param share number
---@return Color shaded
local function shaded(frame, direction, color, share)
    local strength = share * ( frame:Facing(direction) > 0 and 1 or FAR_SHARE )

    return Color(color.r, color.g, color.b, 255 * math.Clamp(strength, 0, 1))
end

--- Returns the unjoined node under the cursor, or nil when none is within the pick angle.
---@param view table
---@param cursor table
---@return number|nil node
local function pickNode(view, cursor)
    local node
    local reach = PICK_ANGLE

    for i = 1, #view.nodes do
        local angle = vector.Angle(cursor, view.nodes[i])
        if ( angle < reach and !view.joined[i] ) then
            node = i
            reach = angle
        end
    end

    return node
end

--- Turns the mouse into joins: press on a node to take hold of it, drag to another and let go to join the two. The colours stay up until the first node is taken hold of, which hides them; nothing can be held in the study time right after a reveal.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    if ( frame.time < view.revealUntil ) then
        view.held = nil
        return
    end

    local hovered = pickNode(view, frame.cursor)
    frame:Hover(hovered, hovered and { direction = view.nodes[hovered] } or nil)

    if ( !view.held and frame.bLeftPressed ) then
        view.held = pickNode(view, frame.cursor)

        if ( view.held ) then
            view.bHidden = true
            frame:Press("grab", { sound = SOUND_CLICK, direction = view.nodes[view.held] })
        end
    end

    if ( !view.held or !frame.bLeftReleased ) then return end

    local first = view.held
    local second = pickNode(view, frame.cursor)

    view.held = nil

    if ( !second or second == first ) then
        frame:Feedback("drop", { direction = view.nodes[first] })
        return
    end

    frame:Send({ "join", frame.time, first, second })
    frame:Press("drop", { direction = view.nodes[second] })
end

--- Takes the server's word on a join: a right one stays for good, and a wrong one shows the colours again from the reveal time.
---@param view table
---@param update table
---@param frame table
function TYPE:OnUpdate(view, update, frame)
    if ( !istable(update) ) then return end

    if ( isnumber(update.reveal) ) then
        view.revealUntil = update.reveal + view.studyTime
        view.bHidden = false
        view.held = nil
        frame:Feedback("reveal")

        return
    end

    if ( !istable(update.joined) ) then return end

    local count = 0

    for _, node in ipairs(update.joined) do
        if ( view.joined[node] != nil ) then
            view.joined[node] = true
        end
    end

    for i = 1, #view.joined do
        if ( view.joined[i] ) then
            count = count + 1
        end
    end

    frame:Feedback("progress", { count = count / 2, total = #view.nodes / 2, direction = view.nodes[update.joined[2]] })
end

--- Draws the barrier as a band round the sphere's middle, and each node as a rimmed disc: in its colour with its shape inside until a node is taken hold of after a reveal, and once joined, blank otherwise. Joined partners are tied by an arc in their colour, and the held node trails a line to the cursor.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local bRevealing = !view.bHidden
    local pole = { 0, 0, 1 }

    frame:DrawRing(pole, math.pi * 0.5, Color(COLOR_BARRIER.r, COLOR_BARRIER.g, COLOR_BARRIER.b, 110), 48, BARRIER_WIDTH, BARRIER_LIFT)
    frame:DrawRing(pole, math.pi * 0.5, Color(255, 255, 255, 90), 48, 0.08, BARRIER_LIFT + 0.05)

    local partner = {}

    for i = 1, #view.nodes do
        local direction = view.nodes[i]
        local shown = frame:Appear(i)
        local piece = ( bRevealing or view.joined[i] ) and PIECES[view.colours[i]] or nil
        local color = shaded(frame, direction, piece and piece.color or COLOR_BLANK, shown * ( piece and 1 or 0.55 ))

        frame:DrawRing(direction, RIM_ANGLE, color, 18, ( view.held == i ) and 0.2 or 0.12)

        if ( piece ) then
            frame:DrawGlow(direction, 1.8, shaded(frame, direction, piece.color, shown * 0.7))
            piece.draw(frame, direction, color)
        end

        if ( view.joined[i] ) then
            local other = partner[view.colours[i]]
            if ( other ) then
                frame:DrawArc(view.nodes[other], direction, shaded(frame, direction, piece.color, 0.8), 1.03, 0.1)
            end

            partner[view.colours[i]] = i
        end
    end

    if ( view.held ) then
        frame:DrawArc(view.nodes[view.held], frame.cursor, frame.colors.held, 1.03, 0.1)
    end
end

marauth.puzzle:RegisterType("colour_memory", TYPE)
