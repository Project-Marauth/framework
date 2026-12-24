--- Laser web, after the Combine fabricator's hologram: emitters hang in the air round the device, each firing a laser at a core, and each laser has a node floating somewhere along the way. Carry every core to the one place where all of its lasers run through their nodes. A laser is red while it misses its node and turns cyan the moment it passes through. The places that solve it never leave the server; the client gets the emitters, the nodes and where each core sits.
---@realm shared

local vector = marauth.puzzle.vector

-- Sphere radii from the centre a core may be carried, and the slack the server gives that limit.
local LIMIT = 1.5
local LIMIT_SLACK = 0.05

-- Sphere radii a solving place may sit from the centre, and the least two of them keep apart.
local SOLUTION_REACH = 0.85
local SOLUTION_SPACING = 0.7

-- Sphere radii an emitter hangs from its core's solving place, the least angle between two lasers of one core, and where a node floats along its laser.
local EMITTER_MIN = 1.1
local EMITTER_MAX = 1.7
local LASER_SPREAD = 0.7
local NODE_SHARE_MIN = 0.35
local NODE_SHARE_MAX = 0.75

-- Sphere radii a core starts from its solving place, and the hit radii every node keeps from its laser at the start.
local START_MIN = 0.5
local START_MAX = 0.9
local START_CLEARANCE = 2.5

-- Tries each draw gets before the last candidate stands.
local PLACE_TRIES = 80

-- How far ahead of the server's clock, and how far behind it, a move's time may claim to be.
local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

local TYPE = {}
TYPE.name = "@puzzle.laser_web.name"
TYPE.hint = "@puzzle.laser_web.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "node", "teal", "@puzzle.laser_web.legend.carry" }, { "target", "ice", "@puzzle.laser_web.legend.line" } }
TYPE.controls = "@puzzle.laser_web.controls"
TYPE.shell = "none"
TYPE.bCore = false
TYPE.bCursor = false

TYPE.tiers = {
    { cores = 1, lasers = 2, hit = 0.1 },
    { cores = 1, lasers = 3, hit = 0.09 },
    { cores = 2, lasers = 3, hit = 0.08 },
    { cores = 3, lasers = 3, hit = 0.07 },
}

TYPE.ease = {
    hit = { 0.006, 0.13 },
}

--- Returns `a + b * scale`.
---@param a table
---@param b table
---@param scale number
---@return table sum
local function added(a, b, scale)
    return { a[1] + b[1] * scale, a[2] + b[2] * scale, a[3] + b[3] * scale }
end

--- Returns how far apart two places are.
---@param a table
---@param b table
---@return number distance
local function distance(a, b)
    return vector.Length(added(a, b, -1))
end

--- Returns a place pulled back inside the ball a core may be carried in.
---@param position table
---@return table position
local function limited(position)
    local length = vector.Length(position)
    if ( length <= LIMIT ) then return position end

    return { position[1] / length * LIMIT, position[2] / length * LIMIT, position[3] / length * LIMIT }
end

--- Returns how far a node floats from the laser an emitter fires at a core.
---@param node table
---@param emitter table
---@param core table Where the core sits.
---@return number distance
local function laserGap(node, emitter, core)
    local along = added(core, emitter, -1)
    local lengthSqr = vector.Dot(along, along)
    if ( lengthSqr < 1e-9 ) then return distance(node, emitter) end

    local share = math.Clamp(vector.Dot(added(node, emitter, -1), along) / lengthSqr, 0, 1)

    return distance(node, added(emitter, along, share))
end

--- Returns how many of a core's lasers run through their nodes with the core at a place, and whether all of them do.
---@param core table `{ emitters, nodes }`
---@param position table
---@param hit number
---@return number lit
---@return boolean bAll
local function litLasers(core, position, hit)
    local lit = 0

    for i = 1, #core.emitters do
        if ( laserGap(core.nodes[i], core.emitters[i], position) <= hit ) then
            lit = lit + 1
        end
    end

    return lit, lit == #core.emitters
end

--- Reads a place from a client payload: three finite numbers inside the ball a core may be carried in, or nil.
---@param value any
---@return table|nil position
local function readPosition(value)
    if ( !istable(value) ) then return nil end

    local x, y, z = tonumber(value[1]), tonumber(value[2]), tonumber(value[3])
    if ( !x or !y or !z or x != x or y != y or z != z ) then return nil end

    local position = { x, y, z }
    if ( vector.Length(position) > LIMIT + LIMIT_SLACK ) then return nil end

    return position
end

--- Picks where a core solves, clear of the other cores' solving places.
---@param random table
---@param cores table The cores laid so far.
---@return table solution
local function placeSolution(random, cores)
    local solution

    for _ = 1, PLACE_TRIES do
        local direction = random:Direction()
        local bClear = true

        solution = added({ 0, 0, 0 }, direction, random:Range(0.15, SOLUTION_REACH))

        for i = 1, #cores do
            if ( distance(solution, cores[i].solution) < SOLUTION_SPACING ) then
                bClear = false
                break
            end
        end

        if ( bClear ) then break end
    end

    return solution
end

--- Picks the directions a core's lasers arrive from, spread apart so they pin the core to one place.
---@param random table
---@param count number
---@return table directions
local function laserDirections(random, count)
    local directions = {}

    for _ = 1, count do
        local direction

        for _ = 1, PLACE_TRIES do
            local bSpread = true
            direction = random:Direction()

            for i = 1, #directions do
                local angle = vector.Angle(direction, directions[i])
                if ( angle < LASER_SPREAD or angle > math.pi - LASER_SPREAD ) then
                    bSpread = false
                    break
                end
            end

            if ( bSpread ) then break end
        end

        directions[#directions + 1] = direction
    end

    return directions
end

--- Picks where a core starts: away from its solving place, with every laser well clear of its node.
---@param random table
---@param core table
---@param hit number
---@return table position
local function placeStart(random, core, hit)
    local position

    for _ = 1, PLACE_TRIES do
        position = limited(added(core.solution, random:Direction(), random:Range(START_MIN, START_MAX)))

        local bClear = distance(position, core.solution) >= START_MIN * 0.8

        for i = 1, #core.emitters do
            if ( laserGap(core.nodes[i], core.emitters[i], position) < hit * START_CLEARANCE ) then
                bClear = false
                break
            end
        end

        if ( bClear ) then break end
    end

    return position
end

--- Lays a puzzle out: each core's solving place, the emitters round it, a node on each laser, and a start that solves nothing.
---@param random table The attempt's generator.
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local cores = {}

    for _ = 1, knobs.cores do
        local core = { solution = placeSolution(random, cores), emitters = {}, nodes = {}, bDone = false }

        for i, direction in ipairs(laserDirections(random, knobs.lasers)) do
            local emitter = added(core.solution, direction, random:Range(EMITTER_MIN, EMITTER_MAX))

            core.emitters[i] = emitter
            core.nodes[i] = added(emitter, added(core.solution, emitter, -1), random:Range(NODE_SHARE_MIN, NODE_SHARE_MAX))
        end

        core.position = placeStart(random, core, knobs.hit)
        cores[#cores + 1] = core
    end

    return { cores = cores, hit = knobs.hit, lastTime = 0 }
end

--- Carries on after the player stepped away: the time away is not replayed.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
end

--- Returns the emitters, the nodes and where each core sits; the solving places stay out.
---@param state table
---@return table view
function TYPE:GetView(state)
    local cores = {}

    for i, core in ipairs(state.cores) do
        cores[i] = {
            position = { core.position[1], core.position[2], core.position[3] },
            emitters = table.Copy(core.emitters),
            nodes = table.Copy(core.nodes),
            bDone = core.bDone,
        }
    end

    return { cores = cores, hit = state.hit, limit = LIMIT }
end

--- Plays one move, `{ "place", time, coreIndex, position }`: the core is set down there, and it locks once every one of its lasers runs through its node. The web is solved when every core has locked. A move out of order, out of range or for a locked core is refused.
---@param state table
---@param move table
---@param elapsed number Seconds the server has had the puzzle open.
---@return string|nil status
---@return table|nil update
function TYPE:ApplyMove(state, move, elapsed)
    local time = tonumber(move[2])
    if ( !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end
    if ( move[1] != "place" ) then return nil end

    local index = move[3]
    if ( !isnumber(index) or index != index or index != math.floor(index) or index < 1 or index > #state.cores ) then return nil end

    local core = state.cores[index]
    local position = readPosition(move[4])
    if ( !position or core.bDone ) then return nil end

    core.position = position
    state.lastTime = time

    local _, bAll = litLasers(core, position, state.hit)
    if ( !bAll ) then return MARAUTH_PUZZLE_MOVE_OK end

    core.bDone = true

    local done = 0

    for i = 1, #state.cores do
        if ( state.cores[i].bDone ) then
            done = done + 1
        end
    end

    if ( done == #state.cores ) then return MARAUTH_PUZZLE_MOVE_SOLVED end

    return MARAUTH_PUZZLE_MOVE_OK, { done = index, count = done }
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("laser_web", TYPE)
    return
end

-- Sphere radii a core may sit from the aim and still be picked up, and the radii one notch of the wheel pushes or pulls it.
local PICK_REACH = 0.22
local WHEEL_STEP = 0.03

-- Nearest and farthest a held core may be carried from the eye, in sphere radii.
local HOLD_MIN = 1
local HOLD_MAX = 8

-- Share of the hit radius the client waits for before it sets a core down as solved, so the server always agrees.
local SURE_SHARE = 0.85

-- Sizes in units: a core's glow, a node's glow, an emitter's flare, and the spikes round a node its laser misses.
local CORE_SIZE = 2.6
local NODE_SIZE = 1.5
local EMITTER_SIZE = 1.8
local SPIKE_INNER = 0.45
local SPIKE_OUTER = 0.85
local SPIKES = 14

--- Returns a colour at a share of full strength.
---@param color Color
---@param share number
---@return Color tinted
local function tinted(color, share)
    return Color(color.r, color.g, color.b, 255 * math.Clamp(share, 0, 1))
end

--- Returns the core nearest the player's aim within reach that has not locked, or nil.
---@param view table
---@param frame table
---@return number|nil index
local function pickedCore(view, frame)
    local index
    local best = PICK_REACH

    for i, core in ipairs(view.cores) do
        if ( !core.bDone ) then
            local offset = added(core.position, frame.eyeLocal, -1)
            local along = vector.Dot(offset, frame.aimLocal)
            local gap = ( along > 0 ) and distance(offset, added({ 0, 0, 0 }, frame.aimLocal, along)) or math.huge
            if ( gap <= best ) then
                index = i
                best = gap
            end
        end
    end

    return index
end

--- Lets the held core go where it is and tells the server.
---@param view table
---@param frame table
---@param event string The feedback event: "drop", or "set" when the core sits where it solves.
local function release(view, frame, event)
    local index = view.held
    local position = view.cores[index].position

    view.held = nil
    frame:Send({ "place", frame.time, index, position })
    frame:Press(event, { direction = position })
end

--- Turns the mouse into moves: pick up the core under the aim, carry it at arm's length along the aim, push and pull it with the wheel, and set it down on release or the moment every one of its lasers runs through its node.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    if ( !view.held ) then
        local hovered = pickedCore(view, frame)
        frame:Hover(hovered, hovered and { direction = view.cores[hovered].position } or nil)
    end

    if ( !view.held and frame.bLeftPressed ) then
        local index = pickedCore(view, frame)
        if ( index ) then
            view.held = index
            view.reach = math.Clamp(distance(view.cores[index].position, frame.eyeLocal), HOLD_MIN, HOLD_MAX)
            view.lit = litLasers(view.cores[index], view.cores[index].position, view.hit)
            frame:Press("grab", { direction = view.cores[index].position })
        end
    end

    local index = view.held
    if ( !index ) then return end

    local core = view.cores[index]

    view.reach = math.Clamp(view.reach + frame.wheel * WHEEL_STEP, HOLD_MIN, HOLD_MAX)
    core.position = limited(added(frame.eyeLocal, frame.aimLocal, view.reach))
    frame:Input()

    local lit = litLasers(core, core.position, view.hit)
    if ( lit > view.lit ) then
        frame:Feedback("signal", { level = lit, direction = core.position })
    end

    view.lit = lit

    local _, bSure = litLasers(core, core.position, view.hit * SURE_SHARE)
    if ( bSure ) then
        release(view, frame, "set")
    elseif ( frame.bLeftReleased ) then
        release(view, frame, "drop")
    end
end

--- Takes the server's word that a core has locked.
---@param view table
---@param update table
---@param frame table
function TYPE:OnUpdate(view, update, frame)
    local core = view.cores[update.done]
    if ( !core ) then return end

    core.bDone = true
    frame:Feedback("progress", { count = update.count, total = #view.cores, direction = core.position })
end

--- Draws each emitter as a flare, its laser to the core and the node along the way: red and ringed with spikes while the laser misses, thin cyan with a warm node once it passes through. A core is a white orb, ringed in amber while held and blue once locked. Spikes and rings tell the states apart as well as colour does.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local colors = frame.colors
    local fade = view.fade or 1
    local order = 0

    for index, core in ipairs(view.cores) do
        local position = frame:ToWorld(core.position)
        local shown = frame:Appear(order) * fade

        order = order + 1

        for i = 1, #core.emitters do
            local grown = frame:Appear(order) * fade
            local emitter = frame:ToWorld(core.emitters[i])
            local node = frame:ToWorld(core.nodes[i])
            local bLit = core.bDone or laserGap(core.nodes[i], core.emitters[i], core.position) <= view.hit

            order = order + 1

            if ( grown > 0 ) then
                local color = tinted(bLit and colors.cyan or colors.red, grown)

                frame:Beam(emitter, emitter + ( position - emitter ) * grown, bLit and 0.14 or 0.22, color)
                frame:Glow(emitter, EMITTER_SIZE, color)
                frame:Glow(emitter, EMITTER_SIZE * 0.4, tinted(colors.white, grown))

                if ( bLit ) then
                    frame:Glow(node, NODE_SIZE, tinted(colors.warm, grown))
                    frame:Glow(node, NODE_SIZE * 0.45, tinted(colors.white, grown))
                else
                    frame:Glow(node, NODE_SIZE * 1.2, color)
                    frame:Glow(node, NODE_SIZE * 0.4, tinted(colors.warm, grown))
                    frame:Starburst(node, SPIKE_INNER, SPIKE_OUTER, SPIKES, color, frame.age * 0.6 + i)
                end
            end
        end

        if ( shown > 0 ) then
            local bHeld = view.held == index
            local tint = core.bDone and colors.blue or colors.ice

            frame:Glow(position, CORE_SIZE * ( core.bDone and 1.3 or 1 ), tinted(tint, shown))
            frame:Glow(position, CORE_SIZE * 0.5, tinted(colors.white, shown))

            if ( bHeld ) then
                frame:FacingCircle(position, 0.55, 0.12, colors.held, 20)
            elseif ( core.bDone ) then
                frame:FacingCircle(position, 0.5, 0.1, colors.cyan, 20)
            end
        end
    end
end

--- Draws the web's ending in place of the sphere's: a solved web holds every laser cyan and every core blue for a moment and then fades, as the fabricator's does; a failed one fades as it stood.
---@param view table
---@param frame table
---@param share number How far the ending has run, from 0 to 1.
---@param bSolved boolean
function TYPE:DrawEnding(view, frame, share, bSolved)
    if ( bSolved ) then
        for _, core in ipairs(view.cores) do
            core.bDone = true
        end
    end

    view.held = nil
    view.fade = math.Clamp(( 1 - share ) * 2, 0, 1)
    self:Draw(view, frame)
end

marauth.puzzle:RegisterType("laser_web", TYPE)
