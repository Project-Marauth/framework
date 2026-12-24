--- Wire routing, after the wiring the Combine hide inside walls: wires run behind the wall from a live port to the bolts they feed, and show only where the tool scans. A few junction rings sit along them. Each ring holds a piece or two of wire, and turning one a quarter at a time with primary fire reroutes the power. Every bolt must be fed; tripwire taps beside the rings must stay dark while hacking. Played on the device's own surface, not the sphere: the device answers `GetPuzzleSurface()` with `{ origin, right, up, normal, width, height }`.
---@realm shared

-- Sides of a cell as single bits, clockwise from up.
local NORTH, EAST, SOUTH, WEST = 1, 2, 4, 8
local SIDES = { NORTH, EAST, SOUTH, WEST }
local ALL_SIDES = NORTH + EAST + SOUTH + WEST
local OPPOSITE = { [NORTH] = SOUTH, [EAST] = WEST, [SOUTH] = NORTH, [WEST] = EAST }
local STEP = { [NORTH] = { 0, -1 }, [EAST] = { 1, 0 }, [SOUTH] = { 0, 1 }, [WEST] = { -1, 0 } }

-- Chance a straight piece inside a ring carries a stub to one side.
local STUB_CHANCE = 0.5

-- Scrambles tried for a start that leaves a bolt unfed and powers no tap.
local SCRAMBLE_TRIES = 30

-- Shortest and longest dead run laid out from a stub, in cells.
local DECOY_MIN = 2
local DECOY_MAX = 5

-- Ring positions the clean-solve check looks at before it gives up and takes a tap out.
local SOLVE_BUDGET = 2500

local CLOCK_LEAD = 0.3
local CLOCK_LAG = 2

local TYPE = {}
TYPE.name = "@puzzle.wire_routing.name"
TYPE.hint = "@puzzle.wire_routing.hint"

-- The legend under the hint: the glyph each kind of piece carries, its colour, and what it is for.
TYPE.legend = { { "bolt", "cyan", "@puzzle.wire_routing.legend.power" }, { "rotate", "green", "@puzzle.wire_routing.legend.turn" }, { "plug", "amber", "@puzzle.wire_routing.legend.feed" }, { "warning", "red", "@puzzle.wire_routing.legend.tripwire" } }
TYPE.controls = "@puzzle.wire_routing.controls"
TYPE.bSphere = false

-- `wander` is the chance a run ignores its goal for a step, `decoys` the dead runs that lead off the rings, `scan` the radius in cells the tool shows, and `bChain` lets rings sit side by side.
TYPE.tiers = {
    { columns = 4, rows = 3, outputs = 2, rings = 2, alarms = 0, decoys = 0, wander = 0.25, scan = 1.4 },
    { columns = 5, rows = 4, outputs = 2, rings = 4, alarms = 1, decoys = 2, wander = 0.35, scan = 1.3 },
    { columns = 7, rows = 5, outputs = 3, rings = 6, alarms = 2, decoys = 4, wander = 0.45, scan = 1.15, bChain = true },
    { columns = 8, rows = 6, outputs = 4, rings = 8, alarms = 4, decoys = 6, wander = 0.55, scan = 1, bChain = true },
}

TYPE.ease = {
    alarms = { -0.5, 0 },
    scan = { 0.1, 1.6 },
}

--- Returns whether a side mask has a side.
---@param mask number
---@param side number
---@return boolean
local function hasSide(mask, side)
    return math.floor(mask / side) % 2 == 1
end

--- Returns how many sides a mask has.
---@param mask number
---@return number count
local function sideCount(mask)
    local count = 0

    for i = 1, 4 do
        if ( hasSide(mask, SIDES[i]) ) then
            count = count + 1
        end
    end

    return count
end

--- Turns a side mask clockwise by quarter turns.
---@param mask number
---@param turns number
---@return number mask
local function turn(mask, turns)
    for _ = 1, turns % 4 do
        local turned = 0

        for i = 1, 4 do
            if ( hasSide(mask, SIDES[i]) ) then
                turned = turned + SIDES[i % 4 + 1]
            end
        end

        mask = turned
    end

    return mask
end

--- Returns the cell index of a grid position, or nil off the grid.
---@param board table
---@param column number
---@param row number
---@return number|nil index
local function indexOf(board, column, row)
    if ( column < 1 or row < 1 or column > board.columns or row > board.rows ) then return nil end

    return ( row - 1 ) * board.columns + column
end

--- Returns the grid position of a cell index.
---@param board table
---@param index number
---@return number column
---@return number row
local function positionOf(board, index)
    return ( index - 1 ) % board.columns + 1, math.floor(( index - 1 ) / board.columns) + 1
end

--- Powers every piece of wire in a cell that reaches one of its sides, and queues the ones newly lit.
---@param board table
---@param powered table Cell index to the set of its powered pieces.
---@param queue table
---@param index number
---@param side number The side the power arrives at.
local function energise(board, powered, queue, index, side)
    local cell = board.cells[index]

    for piece = 1, #cell.links do
        if ( hasSide(turn(cell.links[piece], cell.turns), side) and !( powered[index] and powered[index][piece] ) ) then
            powered[index] = powered[index] or {}
            powered[index][piece] = true
            queue[#queue + 1] = { index, piece }
        end
    end
end

--- Floods power from the port along every joined piece of wire.
---@param board table A state or a view: both carry `columns`, `rows`, `port`, `sockets` and `cells`.
---@return table powered Cell index to the set of its powered pieces.
---@return table lit Whether each bolt is fed, in the order of `sockets`.
---@return boolean bAll Whether every bolt is fed.
local function flood(board)
    local powered = {}
    local queue = {}

    energise(board, powered, queue, indexOf(board, 1, board.port), WEST)

    while ( #queue > 0 ) do
        local entry = table.remove(queue)
        local index = entry[1]
        local cell = board.cells[index]
        local column, row = positionOf(board, index)
        local mask = turn(cell.links[entry[2]], cell.turns)

        for _, side in ipairs(SIDES) do
            local neighbour = hasSide(mask, side) and indexOf(board, column + STEP[side][1], row + STEP[side][2]) or nil
            if ( neighbour ) then
                energise(board, powered, queue, neighbour, OPPOSITE[side])
            end
        end
    end

    local lit = {}
    local bAll = true

    for i, row in ipairs(board.sockets) do
        local index = indexOf(board, board.columns, row)
        local cell = board.cells[index]

        lit[i] = false

        for piece = 1, #cell.links do
            if ( powered[index] and powered[index][piece] and hasSide(turn(cell.links[piece], cell.turns), EAST) ) then
                lit[i] = true
            end
        end

        bAll = bAll and lit[i]
    end

    return powered, lit, bAll
end

--- Returns whether any tripwire tap is powered.
---@param board table
---@param powered table
---@return boolean
local function alarmPowered(board, powered)
    for index, cell in ipairs(board.cells) do
        if ( cell.bAlarm and powered[index] ) then return true end
    end

    return false
end

--- Returns the sides a run may leave a cell by, shuffled, with the one that leads nearest the goal usually first.
---@param random table
---@param column number
---@param row number
---@param goal table `{ column, row }`
---@param wander number Chance the sides stay shuffled with no lean.
---@return table sides
local function stepOrder(random, column, row, goal, wander)
    local sides = random:Shuffle({ NORTH, EAST, SOUTH, WEST })
    if ( random:Next() < wander ) then return sides end

    local best = 1
    local bestGap = math.huge

    for i, side in ipairs(sides) do
        local gap = math.abs(column + STEP[side][1] - goal[1]) + math.abs(row + STEP[side][2] - goal[2])
        if ( gap < bestGap ) then
            best = i
            bestGap = gap
        end
    end

    sides[1], sides[best] = sides[best], sides[1]

    return sides
end

--- Walks a run that never crosses itself from the last cell of `path` until it steps on a cell in `reached`, extending `path` in place.
---@param random table
---@param board table
---@param path table List of cell indices; the walk carries on from its last one.
---@param visited table Cell indices the run may not enter.
---@param goal table `{ column, row }` the run leans towards.
---@param reached table Cell indices that end the run.
---@return boolean bFound
local function walk(random, board, path, visited, goal, reached)
    local tip = path[#path]
    if ( reached[tip] ) then return true end

    local column, row = positionOf(board, tip)

    for _, side in ipairs(stepOrder(random, column, row, goal, board.wander or 0.25)) do
        local nextIndex = indexOf(board, column + STEP[side][1], row + STEP[side][2])
        if ( nextIndex and !visited[nextIndex] ) then
            visited[nextIndex] = true
            path[#path + 1] = nextIndex

            if ( walk(random, board, path, visited, goal, reached) ) then return true end

            path[#path] = nil
        end
    end

    return false
end

--- Returns the side of one cell that faces a neighbouring cell.
---@param board table
---@param from number
---@param to number
---@return number side
local function sideTowards(board, from, to)
    local column, row = positionOf(board, from)
    local otherColumn, otherRow = positionOf(board, to)

    for side, step in pairs(STEP) do
        if ( column + step[1] == otherColumn and row + step[2] == otherRow ) then return side end
    end

    return NORTH
end

--- Adds a side to a cell of the route, once.
---@param route table
---@param index number
---@param side number
local function addSide(route, index, side)
    local mask = route[index] or 0
    if ( hasSide(mask, side) ) then return end

    route[index] = mask + side
end

--- Lays a run's wire into the route: every cell on it gains the sides that join it to its neighbours on the run.
---@param board table
---@param route table Cell index to the side mask the solved wall needs there.
---@param path table
local function layRun(board, route, path)
    for i = 1, #path - 1 do
        local side = sideTowards(board, path[i], path[i + 1])

        addSide(route, path[i], side)
        addSide(route, path[i + 1], OPPOSITE[side])
    end
end

--- Lays the solved wall out: one run from the port to the first bolt, and a run from every other bolt back to the wire already laid.
---@param random table
---@param board table
---@return table route Cell index to the side mask the solved wall needs there.
local function layRoute(random, board)
    local route = {}
    local start = indexOf(board, 1, board.port)

    route[start] = WEST

    for i, row in ipairs(board.sockets) do
        local socket = indexOf(board, board.columns, row)
        local visited = {}
        local reached = {}
        local path

        if ( i == 1 ) then
            path = { start }
            visited[start] = true
            reached[socket] = true
            walk(random, board, path, visited, { board.columns, row }, reached)
        else
            for index in pairs(route) do
                reached[index] = true
            end

            path = { socket }
            visited[socket] = true
            walk(random, board, path, visited, { 1, board.port }, reached)
        end

        layRun(board, route, path)
        addSide(route, socket, EAST)
    end

    return route
end

--- Returns whether a cell sits beside a ring.
---@param board table
---@param rings table Cell indices that hold a ring.
---@param index number
---@return boolean bBeside
local function besideRing(board, rings, index)
    local column, row = positionOf(board, index)

    for _, side in ipairs(SIDES) do
        local neighbour = indexOf(board, column + STEP[side][1], row + STEP[side][2])
        if ( neighbour and rings[neighbour] ) then return true end
    end

    return false
end

--- Picks the cells that hold a ring: branches first, then bends, then straights, apart from one another while the wall has room unless chained rings are allowed.
---@param random table
---@param board table
---@param route table
---@param count number
---@param bChain? boolean Whether rings may sit side by side from the start.
---@return table rings Cell indices set to true.
local function pickRings(random, board, route, count, bChain)
    local ranked = { {}, {}, {} }

    for index = 1, #board.cells do
        local mask = route[index]
        local sides = mask and sideCount(mask) or 4
        if ( sides < 4 ) then
            local bStraight = mask == NORTH + SOUTH or mask == EAST + WEST
            local class = ( sides == 3 ) and 1 or ( bStraight and 3 or 2 )

            ranked[class][#ranked[class] + 1] = index
        end
    end

    local order = {}

    for class = 1, 3 do
        for _, index in ipairs(random:Shuffle(ranked[class])) do
            order[#order + 1] = index
        end
    end

    local rings = {}
    local chosen = 0

    for pass = bChain and 2 or 1, 2 do
        for _, index in ipairs(order) do
            if ( chosen < count and !rings[index] and ( pass == 2 or !besideRing(board, rings, index) ) ) then
                rings[index] = true
                chosen = chosen + 1
            end
        end
    end

    return rings
end

--- Returns the pieces of wire a ring holds for the mask the solved wall needs of it: a bend comes with its mirror bend, making the S the rings are known by, and a straight may carry a stub.
---@param random table
---@param mask number
---@return table links
local function ringLinks(random, mask)
    local sides = sideCount(mask)
    local bStraight = mask == NORTH + SOUTH or mask == EAST + WEST

    if ( sides == 2 and !bStraight ) then return { mask, ALL_SIDES - mask } end

    if ( bStraight and random:Next() < STUB_CHANCE ) then
        local bFirst = random:Next() < 0.5
        local stub = ( mask == NORTH + SOUTH ) and ( bFirst and EAST or WEST ) or ( bFirst and NORTH or SOUTH )

        return { mask + stub }
    end

    return { mask }
end

--- Gives every empty cell beside a ring a dead stub of wire that points at the ring, and returns those cells.
---@param board table
---@return table stubs Cell indices, in order.
local function layStubs(board)
    local stubs = {}

    for index = 1, #board.cells do
        if ( board.cells[index].bRing ) then
            local column, row = positionOf(board, index)

            for _, side in ipairs(SIDES) do
                local neighbour = indexOf(board, column + STEP[side][1], row + STEP[side][2])
                if ( neighbour and #board.cells[neighbour].links == 0 ) then
                    board.cells[neighbour].links = { OPPOSITE[side] }
                    stubs[#stubs + 1] = neighbour
                end
            end
        end
    end

    return stubs
end

--- Lengthens some of the stubs into dead runs that wander off through empty wall, so a ring has more than one way that looks right. Returns the cell each run ends on.
---@param random table
---@param board table
---@param stubs table Stub cells, shuffled.
---@param count number Dead runs to lay.
---@return table ends Cell indices, in order.
local function layDecoys(random, board, stubs, count)
    local ends = {}

    for _, start in ipairs(stubs) do
        if ( #ends >= count ) then break end

        local tip = start
        local length = 0
        local goal = random:Int(DECOY_MIN, DECOY_MAX)

        while ( length < goal ) do
            local column, row = positionOf(board, tip)
            local nextIndex
            local nextSide

            for _, side in ipairs(random:Shuffle({ NORTH, EAST, SOUTH, WEST })) do
                local neighbour = indexOf(board, column + STEP[side][1], row + STEP[side][2])
                if ( neighbour and #board.cells[neighbour].links == 0 ) then
                    nextIndex, nextSide = neighbour, side
                    break
                end
            end

            if ( !nextIndex ) then break end

            board.cells[tip].links[1] = board.cells[tip].links[1] + nextSide
            board.cells[nextIndex].links = { OPPOSITE[nextSide] }
            tip = nextIndex
            length = length + 1
        end

        if ( length > 0 ) then
            ends[#ends + 1] = tip
        end
    end

    return ends
end

--- Returns a key for the shape a ring shows at a number of turns, the same for two turns that look alike.
---@param cell table
---@param turns number
---@return string key
local function shapeKey(cell, turns)
    local masks = {}

    for piece = 1, #cell.links do
        masks[piece] = turn(cell.links[piece], turns)
    end

    table.sort(masks)

    return table.concat(masks, ",")
end

--- Returns the turns that leave a ring looking unlike its solved shape.
---@param cell table
---@return table turns
local function wrongTurns(cell)
    local solved = shapeKey(cell, 0)
    local turns = {}

    for turnCount = 1, 3 do
        if ( shapeKey(cell, turnCount) != solved ) then
            turns[#turns + 1] = turnCount
        end
    end

    return turns
end

--- Returns how many rings show their solved shape at a set of turns.
---@param board table
---@param rings table Cell indices of the rings, in order.
---@param turns table Turns per ring, in the same order.
---@return number count
local function solvedCount(board, rings, turns)
    local count = 0

    for i, index in ipairs(rings) do
        local cell = board.cells[index]
        if ( shapeKey(cell, turns[i]) == shapeKey(cell, 0) ) then
            count = count + 1
        end
    end

    return count
end

--- Returns whether the wall can be solved from where its rings stand without ever powering a dark tap. Searches the positions nearest solved first and gives up past a budget, which counts as no.
---@param board table
---@param rings table Cell indices of the rings, in order.
---@return boolean bSolvable
local function solvableClean(board, rings)
    local start = {}

    for i, index in ipairs(rings) do
        start[i] = board.cells[index].turns
    end

    local seen = { [table.concat(start)] = true }
    local stack = { start }
    local looked = 0
    local bSolvable = false

    while ( #stack > 0 and !bSolvable and looked < SOLVE_BUDGET ) do
        local turns = table.remove(stack)
        local found = {}

        looked = looked + 1

        for i = 1, #rings do
            local nextTurns = {}

            for k, index in ipairs(rings) do
                nextTurns[k] = ( k == i ) and ( turns[k] + 1 ) % 4 or turns[k]
                board.cells[index].turns = nextTurns[k]
            end

            local key = table.concat(nextTurns)

            if ( !seen[key] ) then
                seen[key] = true

                local powered, _, bAll = flood(board)

                if ( !alarmPowered(board, powered) ) then
                    bSolvable = bSolvable or bAll
                    found[#found + 1] = { nextTurns, solvedCount(board, rings, nextTurns) }
                end
            end
        end

        table.sort(found, function(a, b) return a[2] < b[2] end)

        for _, entry in ipairs(found) do
            stack[#stack + 1] = entry[1]
        end
    end

    for i, index in ipairs(rings) do
        board.cells[index].turns = start[i]
    end

    return bSolvable
end

--- Lays a wall out: the port, the bolts, the fixed runs between them, the rings along the runs, dead stubs beside the rings with some lengthened into dead runs, tripwire taps at the ends of dead runs and on stubs the solved wall leaves dark, and every ring turned away from its solved shape. A tap that would force a mistake on the way to the solved wall is taken out again.
---@param random table
---@param knobs table
---@return table state
function TYPE:Generate(random, knobs)
    local rows = {}

    for row = 1, knobs.rows do
        rows[row] = row
    end

    random:Shuffle(rows)

    local state = {
        columns = knobs.columns,
        rows = knobs.rows,
        port = random:Int(1, knobs.rows),
        scan = tonumber(knobs.scan),
        sockets = {},
        cells = {},
        lastTime = 0,
        wander = tonumber(knobs.wander),
    }

    for i = 1, math.min(knobs.outputs, knobs.rows) do
        state.sockets[i] = rows[i]
    end

    table.sort(state.sockets)

    for i = 1, state.columns * state.rows do
        state.cells[i] = { links = {}, turns = 0 }
    end

    local route = layRoute(random, state)
    local rings = pickRings(random, state, route, knobs.rings, knobs.bChain)

    state.wander = nil

    for index = 1, #state.cells do
        local mask = route[index]
        if ( mask ) then
            state.cells[index].links = rings[index] and ringLinks(random, mask) or { mask }
            state.cells[index].bRing = rings[index] or nil
        end
    end

    local stubs = random:Shuffle(layStubs(state))
    local ends = layDecoys(random, state, stubs, tonumber(knobs.decoys) or 0)
    local solved = flood(state)
    local taps = 0
    local candidates = {}

    for _, index in ipairs(ends) do
        candidates[#candidates + 1] = index
    end

    for _, index in ipairs(stubs) do
        candidates[#candidates + 1] = index
    end

    for _, index in ipairs(candidates) do
        local cell = state.cells[index]
        if ( taps < math.floor(knobs.alarms + 0.5) and !solved[index] and !cell.bAlarm and sideCount(cell.links[1]) == 1 ) then
            cell.bAlarm = true
            taps = taps + 1
        end
    end

    local ringList = {}
    local tapList = {}

    for index = 1, #state.cells do
        if ( state.cells[index].bRing ) then
            ringList[#ringList + 1] = index
        elseif ( state.cells[index].bAlarm ) then
            tapList[#tapList + 1] = index
        end
    end

    for _ = 1, SCRAMBLE_TRIES do
        for _, index in ipairs(ringList) do
            local wrong = wrongTurns(state.cells[index])
            state.cells[index].turns = #wrong > 0 and wrong[random:Int(1, #wrong)] or random:Int(0, 3)
        end

        local powered, _, bAll = flood(state)
        if ( !bAll and !alarmPowered(state, powered) ) then break end
    end

    while ( #tapList > 0 and !solvableClean(state, ringList) ) do
        state.cells[table.remove(tapList)].bAlarm = nil
    end

    return state
end

--- Carries on after the player stepped away: the time away is not replayed.
---@param state table
---@param elapsed number
function TYPE:OnResume(state, elapsed)
    state.lastTime = elapsed
end

--- The whole wall goes to the client, which shows only what the tool scans.
---@param state table
---@return table view
function TYPE:GetView(state)
    local cells = {}

    for i, cell in ipairs(state.cells) do
        cells[i] = { links = table.Copy(cell.links), turns = cell.turns, bRing = cell.bRing, bAlarm = cell.bAlarm }
    end

    return { columns = state.columns, rows = state.rows, port = state.port, scan = state.scan, sockets = table.Copy(state.sockets), cells = cells }
end

--- Plays `{ "turn", time, index }`: the ring turns a quarter clockwise. Powering a tripwire tap that was dark is a mistake, even on the turn that feeds the last bolt; feeding every bolt otherwise solves the puzzle. A move out of order, or naming a cell with no ring, is refused.
---@param state table
---@param move table
---@param elapsed number
---@return string|nil status
function TYPE:ApplyMove(state, move, elapsed)
    local time = tonumber(move[2])
    if ( move[1] != "turn" or !time or time != time or time < state.lastTime or time > elapsed + CLOCK_LEAD or time < elapsed - CLOCK_LAG ) then return nil end

    local index = tonumber(move[3])
    local cell = index and index == math.floor(index) and state.cells[index] or nil
    if ( !cell or !cell.bRing ) then return nil end

    local before = alarmPowered(state, flood(state))

    cell.turns = ( cell.turns + 1 ) % 4
    state.lastTime = time

    local powered, _, bAll = flood(state)
    if ( !before and alarmPowered(state, powered) ) then return MARAUTH_PUZZLE_MOVE_MISTAKE end
    if ( bAll ) then return MARAUTH_PUZZLE_MOVE_SOLVED end

    return MARAUTH_PUZZLE_MOVE_OK
end

if ( SERVER ) then
    marauth.puzzle:RegisterType("wire_routing", TYPE)
    return
end

-- Cell sizes from the tool's aim by which the wall has faded to nothing when the tier sets no scan, and over which it fades.
local SCAN_DEFAULT = 1.3
local SCAN_FADE = 0.6

-- Shares of a cell: a wire's width, the radius of its bends, a ring's radius and the radius of the bends inside one.
local WIRE_WIDTH = 0.42
local BEND_RADIUS = 0.5
local RING_RADIUS = 0.46
local RING_BEND = 0.3

-- A ring's line as a share of a wire's width, at rest and under the crosshair.
local RING_WIDTH = 0.5
local RING_HOVER_WIDTH = 0.75

-- Longest step, in cells, between two points of a drawn line, so the scan fades a long straight run along its length.
local LINE_STEP = 0.1

-- Sparks running along live wire from the port: their speed in cells a second, the cells between two of them, the length of one in cells, their size as a multiple of the wire's width and their strength.
local SPARK_SPEED = 1.6
local SPARK_SPACING = 1.5
local SPARK_LENGTH = 0.35
local SPARK_SIZE = 1.8
local SPARK_SHARE = 0.5

-- Shortest stretch of the flow, in cells, a line must span to carry sparks; a line whose both ends lie as far along would flash all at once.
local SPARK_MIN_SPAN = 0.05

-- The scan's outline on the wall: its width as a share of a wire's and its strength.
local SCAN_OUTLINE_WIDTH = 0.3
local SCAN_OUTLINE_ALPHA = 40

-- How fast the bolts, the port and the taps pulse, in radians a second.
local PULSE_RATE = 5

-- The icons that say what the port, the bolts and the taps are: their half height and how far out from the port or bolt they stand, in cells.
local ICON_SIZE = 0.3
local ICON_OFFSET = 0.6

-- Points a bend and a ring are drawn with.
local BEND_POINTS = 8
local RING_POINTS = 28

-- Seconds a ring takes to swing a quarter turn.
local SPIN_TIME = 0.22

-- Strings in the tether from the tool to a held ring, and where the tool sits from the eye: forward, right and down, in units.
local TETHER_STRINGS = 14
local TOOL_FORWARD = 14
local TOOL_RIGHT = 5
local TOOL_DOWN = 6

local COLOR_DEAD = Color(255, 190, 40)
local COLOR_LIVE = Color(70, 220, 255)
local COLOR_RING = Color(90, 255, 150)
local COLOR_ALARM = Color(255, 45, 60)
local COLOR_WHITE = Color(255, 255, 255)
local COLOR_TOOL = Color(90, 255, 150, 160)

local DIRECTION = { [NORTH] = { 0, -1 }, [EAST] = { 1, 0 }, [SOUTH] = { 0, 1 }, [WEST] = { -1, 0 } }

--- Returns the cell size and the world position of the grid's top left corner on the surface. A column is kept free on either side for the port and the bolts.
---@param view table
---@param surface table
---@return number size
---@return Vector corner
local function layout(view, surface)
    local size = math.min(surface.width / ( view.columns + 2 ), surface.height / view.rows)
    local corner = surface.origin - surface.right * ( size * view.columns * 0.5 ) + surface.up * ( size * view.rows * 0.5 ) + surface.normal * 0.5

    return size, corner
end

--- Returns where the player's aim meets the surface, in cells from the grid's top left corner, or nil.
---@param view table
---@param frame table
---@return number|nil x
---@return number|nil y
local function aimedPoint(view, frame)
    local surface = frame.surface
    if ( !surface ) then return nil end

    local facing = frame.aim:Dot(surface.normal)
    if ( math.abs(facing) < 0.01 ) then return nil end

    local distance = ( surface.origin - frame.eye ):Dot(surface.normal) / facing
    if ( distance <= 0 ) then return nil end

    local size, corner = layout(view, surface)
    local offset = frame.eye + frame.aim * distance - corner

    return offset:Dot(surface.right) / size, -offset:Dot(surface.up) / size
end

--- Returns the ring under a point on the grid, or nil.
---@param view table
---@param x number
---@param y number
---@return number|nil index
local function ringAt(view, x, y)
    local index = indexOf(view, math.floor(x) + 1, math.floor(y) + 1)
    if ( !index or !view.cells[index].bRing ) then return nil end

    return index
end

--- Returns the lines a piece of wire is drawn as inside its cell, as lists of points in cells from the cell's centre: a straight, a bend rounded to `radius`, or arms meeting at the centre.
---@param mask number
---@param radius number
---@return table lines
local function wireLines(mask, radius)
    local sides = {}

    for i = 1, 4 do
        if ( hasSide(mask, SIDES[i]) ) then
            sides[#sides + 1] = DIRECTION[SIDES[i]]
        end
    end

    if ( #sides == 2 and sides[1][1] + sides[2][1] != 0 ) then
        local first, second = sides[1], sides[2]
        local line = { { first[1] * 0.5, first[2] * 0.5 } }

        for i = 0, BEND_POINTS do
            local angle = i / BEND_POINTS * math.pi * 0.5
            local cosine, sine = math.cos(angle) * radius, math.sin(angle) * radius

            line[#line + 1] = {
                ( first[1] + second[1] ) * radius - second[1] * cosine - first[1] * sine,
                ( first[2] + second[2] ) * radius - second[2] * cosine - first[2] * sine,
            }
        end

        line[#line + 1] = { second[1] * 0.5, second[2] * 0.5 }

        return { line }
    end

    if ( #sides == 2 ) then
        return { { { sides[1][1] * 0.5, sides[1][2] * 0.5 }, { 0, 0 }, { sides[2][1] * 0.5, sides[2][2] * 0.5 } } }
    end

    local lines = {}

    for i, side in ipairs(sides) do
        lines[i] = { { side[1] * 0.5, side[2] * 0.5 }, { side[1] * 0.25, side[2] * 0.25 }, { 0, 0 } }
    end

    return lines
end

--- Returns the quarter turns a ring is drawn at, part way through its latest turn while it swings.
---@param view table
---@param index number
---@param time number Seconds the hologram has been up.
---@return number turns
local function shownTurns(view, index, time)
    local cell = view.cells[index]
    local spunAt = view.spins and view.spins[index]
    if ( !spunAt ) then return cell.turns end

    return cell.turns - math.Clamp(1 - ( time - spunAt ) / SPIN_TIME, 0, 1)
end

--- Returns how many pieces of wire carry power.
---@param powered table
---@return number count
local function poweredCount(powered)
    local count = 0

    for _, pieces in pairs(powered) do
        count = count + table.Count(pieces)
    end

    return count
end

--- Sends what the scan passes over as feedback: `scan` on each new cell of wire under the aim, and `discover` the first time a ring or a tap comes into full view.
---@param view table
---@param frame table
---@param x? number
---@param y? number
local function sweep(view, frame, x, y)
    if ( !x ) then return end

    local index = indexOf(view, math.floor(x) + 1, math.floor(y) + 1)
    if ( index and index != view.sweptCell ) then
        local cell = view.cells[index]
        view.sweptCell = index

        if ( #cell.links > 0 ) then
            frame:Feedback("scan", { bRing = cell.bRing, bAlarm = cell.bAlarm })
        end
    end

    view.found = view.found or {}
    view.foundCount = view.foundCount or 0

    local reach = ( tonumber(view.scan) or SCAN_DEFAULT ) - SCAN_FADE * 0.5

    for cellIndex, cell in ipairs(view.cells) do
        if ( ( cell.bRing or cell.bAlarm ) and !view.found[cellIndex] ) then
            local column, row = positionOf(view, cellIndex)

            if ( math.sqrt(( x - column + 0.5 ) ^ 2 + ( y - row + 0.5 ) ^ 2) <= reach ) then
                view.found[cellIndex] = true
                view.foundCount = view.foundCount + 1
                frame:Feedback("discover", { count = view.foundCount, bAlarm = cell.bAlarm })
            end
        end
    end
end

--- Turns the ring under the crosshair on a primary fire press and holds it while the button is down. Sends the ring under the aim as hover feedback, what the scan finds, a bolt newly fed as progress, a bolt cut off as lost, and more wire lit as a signal.
---@param view table
---@param frame table
function TYPE:Input(view, frame)
    local x, y = aimedPoint(view, frame)

    view.aimX, view.aimY = x, y
    view.hover = x and ringAt(view, x, y) or nil

    frame:Hover(view.hover)
    sweep(view, frame, x, y)

    if ( !frame.bLeftDown ) then
        view.held = nil
    end

    if ( !frame.bLeftPressed or !view.hover ) then return end

    local poweredBefore, before = flood(view)
    local cell = view.cells[view.hover]

    cell.turns = ( cell.turns + 1 ) % 4
    view.spins = view.spins or {}
    view.spins[view.hover] = frame.age
    view.held = view.hover

    frame:Send({ "turn", frame.time, view.hover })
    frame:Press("set", { sound = "buttons/lightswitch2.wav" })

    local poweredAfter, after = flood(view)
    local fed = 0
    local bNew = false
    local bLost = false

    for i = 1, #after do
        fed = fed + ( after[i] and 1 or 0 )
        bNew = bNew or ( after[i] and !before[i] )
        bLost = bLost or ( before[i] and !after[i] )
    end

    if ( bNew ) then
        frame:Feedback("progress", { count = fed, total = #after })
    elseif ( bLost ) then
        frame:Feedback("lost", { count = fed, total = #after })
    elseif ( poweredCount(poweredAfter) > poweredCount(poweredBefore) ) then
        frame:Feedback("signal", { level = math.min(fed + 1, 5) })
    end
end

--- Tells the tether whether a ring is held, for the cursor's sake.
---@param view table
---@return boolean bHolding
function TYPE:IsHolding(view)
    return view.held != nil
end

--- Returns how much of the wall shows at a point on the grid: all of it near the tool's aim or a held ring, fading to nothing further out, and all of it once the puzzle is solved.
---@param view table
---@param x number
---@param y number
---@return number share
local function scanned(view, x, y)
    if ( view.bComplete ) then return 1 end

    local share = 0

    if ( view.aimX ) then
        local gap = math.sqrt(( x - view.aimX ) ^ 2 + ( y - view.aimY ) ^ 2)
        share = math.Clamp(( ( tonumber(view.scan) or SCAN_DEFAULT ) - gap ) / SCAN_FADE, 0, 1)
    end

    if ( view.held ) then
        local column, row = positionOf(view, view.held)
        local gap = math.sqrt(( x - column + 0.5 ) ^ 2 + ( y - row + 0.5 ) ^ 2)
        share = math.max(share, math.Clamp(( 1.2 - gap ) / 0.5, 0, 1))
    end

    return share
end

--- Returns how bright the sparks run at a distance along the flow of power, from 0 between two sparks to 1 at the middle of one, easing in and out so a spark has no hard edge.
---@param age number Seconds the hologram has been up.
---@param distance number Cells along the flow from the first cell's centre.
---@return number brightness
local function sparkAt(age, distance)
    local phase = ( ( age * SPARK_SPEED - distance ) / SPARK_SPACING ) % 1
    local gap = math.min(phase, 1 - phase) * SPARK_SPACING
    if ( gap >= SPARK_LENGTH ) then return 0 end

    return math.cos(gap / SPARK_LENGTH * math.pi * 0.5) ^ 2
end

--- Queues one line on the wall as a neon tube, each point shown as far as the scan reaches it. Points are in cells from the grid's corner; a line the scan misses altogether is skipped. A live line carries the sparks of the flow: `flow` gives its distance along the flow of power at its first and last point, and the sparks run smoothly from one line into the next. The queue is drawn by `drawQueue`.
---@param view table
---@param frame table
---@param line table List of `{ x, y }`.
---@param width number In units.
---@param color Color
---@param bShown? boolean Whether the line shows whatever the scan.
---@param flow? table `{ from, to }`, cells along the flow at the line's ends. Each point's spark is weighted by the length of line it stands for, so where two lines meet the sparks add up to one.
local function drawLine(view, frame, line, width, color, bShown, flow)
    local surface = frame.surface
    local size, corner = layout(view, surface)
    local points = {}
    local shares = {}
    local lengths = {}
    local length = 0
    local brightest = 0

    for i, point in ipairs(line) do
        local previous = line[i - 1]
        local segment = previous and math.sqrt(( point[1] - previous[1] ) ^ 2 + ( point[2] - previous[2] ) ^ 2) or 0
        local steps = previous and math.max(1, math.ceil(segment / LINE_STEP)) or 1

        for step = previous and 1 or steps, steps do
            local share = step / steps
            local x = previous and Lerp(share, previous[1], point[1]) or point[1]
            local y = previous and Lerp(share, previous[2], point[2]) or point[2]
            local index = #points + 1

            points[index] = corner + surface.right * ( x * size ) - surface.up * ( y * size )
            shares[index] = bShown and 1 or scanned(view, x, y)
            lengths[index] = length + ( previous and segment * share or 0 )
            brightest = math.max(brightest, shares[index])
        end

        length = length + segment
    end

    if ( brightest <= 0 ) then return end

    local entry = { points = points, shares = shares, width = width, color = color }
    local queue = view.drawQueue
    queue[#queue + 1] = entry

    if ( !flow or length <= 0 or math.abs(flow[2] - flow[1]) < SPARK_MIN_SPAN ) then return end

    entry.sparks = {}

    for i, along in ipairs(lengths) do
        local before = lengths[i - 1] and ( along - lengths[i - 1] ) or 0
        local after = lengths[i + 1] and ( lengths[i + 1] - along ) or 0
        local weight = math.min(1, ( before + after ) * 0.5 / LINE_STEP)

        entry.sparks[i] = sparkAt(frame.age, Lerp(along / length, flow[1], flow[2])) * shares[i] * weight
    end
end

--- Draws the queued tubes: every shadow first, so none falls across another tube's glow, then the tubes and their sparks, then the queued glows.
---@param view table
---@param frame table
local function drawQueue(view, frame)
    local queue = view.drawQueue

    for _, entry in ipairs(queue) do
        frame:TubeShade(entry.points, entry.width, entry.shares)
    end

    for _, entry in ipairs(queue) do
        frame:Tube(entry.points, entry.width, entry.color, entry.shares, true)

        if ( entry.sparks ) then
            for i, brightness in ipairs(entry.sparks) do
                if ( brightness > 0 ) then
                    frame:Glow(entry.points[i], entry.width * SPARK_SIZE, ColorAlpha(COLOR_WHITE, 255 * SPARK_SHARE * brightness))
                end
            end
        end
    end

    for _, glow in ipairs(view.drawGlows) do
        frame:Glow(glow.position, glow.size, glow.color)
    end

    for _, icon in ipairs(view.drawIcons or {}) do
        frame:Icon(icon.position, icon.kind, icon.size, icon.color)
    end
end

--- Returns a circle on the wall as a line of points in cells.
---@param x number
---@param y number
---@param radius number
---@return table line
local function circleLine(x, y, radius)
    local line = {}

    for i = 0, RING_POINTS do
        local angle = i / RING_POINTS * math.pi * 2
        line[#line + 1] = { x + math.cos(angle) * radius, y + math.sin(angle) * radius }
    end

    return line
end

--- Maps the flow of power: for every powered cell, how many cells it lies from the first one and the side the power comes in by.
---@param view table
---@param powered table
---@return table flow `{ dist = {}, entry = {} }` keyed by cell index.
local function flowMap(view, powered)
    local start = indexOf(view, 1, view.port)
    local dist = { [start] = 0 }
    local entry = { [start] = WEST }
    local queue = { start }
    local head = 1

    while ( head <= #queue ) do
        local index = queue[head]
        local cell = view.cells[index]
        local column, row = positionOf(view, index)

        head = head + 1

        for piece = 1, #cell.links do
            if ( powered[index] and powered[index][piece] ) then
                local mask = turn(cell.links[piece], cell.turns)

                for _, side in ipairs(SIDES) do
                    local neighbour = hasSide(mask, side) and indexOf(view, column + STEP[side][1], row + STEP[side][2]) or nil
                    if ( neighbour and powered[neighbour] and !dist[neighbour] ) then
                        dist[neighbour] = dist[index] + 1
                        entry[neighbour] = OPPOSITE[side]
                        queue[#queue + 1] = neighbour
                    end
                end
            end
        end
    end

    return { dist = dist, entry = entry }
end

--- Returns how far along the flow of power a point at the end of a line in a cell lies: the cell's distance at its centre, half a cell less on the side the power comes in by and half a cell more on any other side.
---@param view table
---@param flow table
---@param index number
---@param point table `{ x, y }` in cells.
---@return number distance
local function flowAt(view, flow, index, point)
    local column, row = positionOf(view, index)
    local dx, dy = point[1] - column + 0.5, point[2] - row + 0.5
    local dist = flow.dist[index] or 0

    if ( math.abs(dx) < 0.25 and math.abs(dy) < 0.25 ) then return dist end

    local side

    if ( math.abs(dx) > math.abs(dy) ) then
        side = ( dx > 0 ) and EAST or WEST
    else
        side = ( dy > 0 ) and SOUTH or NORTH
    end

    return dist + ( ( side == flow.entry[index] ) and -0.5 or 0.5 )
end

--- Draws a cell's wire: every piece in amber, or cyan where power reaches it, turned with its ring as the ring swings; a green ring round a junction, white and crossed with four ticks under the crosshair; and a red barred ring on a tripwire tap, whose wire turns red when powered.
---@param view table
---@param frame table
---@param index number
---@param powered table
---@param size number
---@param flow table From `flowMap`.
local function drawCell(view, frame, index, powered, size, flow)
    local cell = view.cells[index]
    local column, row = positionOf(view, index)
    local centreX, centreY = column - 0.5, row - 0.5
    local angle = shownTurns(view, index, frame.age) * math.pi * 0.5
    local cosine, sine = math.cos(angle), math.sin(angle)
    local width = size * WIRE_WIDTH

    for piece = 1, #cell.links do
        local bLive = powered[index] and powered[index][piece]
        local color = bLive and ( cell.bAlarm and COLOR_ALARM or COLOR_LIVE ) or COLOR_DEAD

        for _, line in ipairs(wireLines(cell.links[piece], cell.bRing and RING_BEND or BEND_RADIUS)) do
            local turned = {}

            for i, point in ipairs(line) do
                turned[i] = { centreX + point[1] * cosine - point[2] * sine, centreY + point[1] * sine + point[2] * cosine }
            end

            drawLine(view, frame, turned, width, color, false, bLive and { flowAt(view, flow, index, turned[1]), flowAt(view, flow, index, turned[#turned]) } or nil)
        end
    end

    if ( cell.bRing ) then
        local bHover = view.hover == index or view.held == index

        drawLine(view, frame, circleLine(centreX, centreY, RING_RADIUS), width * ( bHover and RING_HOVER_WIDTH or RING_WIDTH ), bHover and COLOR_WHITE or COLOR_RING)

        if ( bHover ) then
            for _, side in ipairs(SIDES) do
                local step = DIRECTION[side]

                drawLine(view, frame, {
                    { centreX + step[1] * RING_RADIUS * 0.8, centreY + step[2] * RING_RADIUS * 0.8 },
                    { centreX + step[1] * RING_RADIUS * 1.2, centreY + step[2] * RING_RADIUS * 1.2 },
                }, width * 0.4, COLOR_WHITE)
            end
        end
    elseif ( cell.bAlarm ) then
        drawLine(view, frame, circleLine(centreX, centreY, 0.16), width * 0.4, COLOR_ALARM)
        drawLine(view, frame, { { centreX - 0.11, centreY - 0.11 }, { centreX + 0.11, centreY + 0.11 } }, width * 0.4, COLOR_ALARM)

        local share = scanned(view, centreX, centreY)
        if ( share > 0 ) then
            local surface = frame.surface
            local _, corner = layout(view, surface)
            local centre = corner + surface.right * ( centreX * size ) - surface.up * ( centreY * size )
            local pulse = 0.75 + math.sin(frame.age * PULSE_RATE * 1.6) * 0.25

            view.drawGlows[#view.drawGlows + 1] = { position = centre, size = size * 0.6 * pulse, color = ColorAlpha(COLOR_ALARM, 200 * share) }
            view.drawIcons[#view.drawIcons + 1] = { position = centre + surface.up * ( size * 0.42 ), kind = "warning", size = size * ICON_SIZE * 0.8, color = ColorAlpha(COLOR_ALARM, 255 * share) }
        end
    end
end

--- Draws the tether from the tool in hand to the ring it holds: a fan of thin strings to points round the ring.
---@param view table
---@param frame table
---@param size number
---@param corner Vector
local function drawTether(view, frame, size, corner)
    local surface = frame.surface
    local column, row = positionOf(view, view.held)
    local centre = corner + surface.right * ( ( column - 0.5 ) * size ) - surface.up * ( ( row - 0.5 ) * size )
    local tool = frame.eye + frame.aim * TOOL_FORWARD + frame.viewRight * TOOL_RIGHT - frame.viewUp * TOOL_DOWN

    frame:Fan(tool, centre, surface.right, surface.up, size * RING_RADIUS, TETHER_STRINGS, COLOR_RING)
    frame:Glow(tool, 2, COLOR_TOOL)
end

--- Draws the wall as neon tubes: the port and its live lead on the left, the bolts on the right with a light that pulses red until fed and burns cyan after, and between them whatever wire, rings and taps the scan reaches, with sparks running along live wire and a faint outline of the scan round the aim. The port and the bolts stand on the wall itself, so they always show; a solved wall shows in full.
---@param view table
---@param frame table
function TYPE:Draw(view, frame)
    local surface = frame.surface
    if ( !surface ) then return end

    if ( view.bComplete ) then
        view.hover, view.held = nil, nil
    end

    local size, corner = layout(view, surface)
    local powered, lit = flood(view)
    local width = size * WIRE_WIDTH
    local pulse = 0.5 + math.sin(frame.age * PULSE_RATE) * 0.5
    local flow = flowMap(view, powered)

    view.drawQueue = {}
    view.drawGlows = {}
    view.drawIcons = {}

    for index = 1, #view.cells do
        if ( #view.cells[index].links > 0 ) then
            drawCell(view, frame, index, powered, size, flow)
        end
    end

    local portY = view.port - 0.5

    drawLine(view, frame, { { -0.6, portY }, { 0, portY } }, width, COLOR_LIVE, true, { -1.1, -0.5 })

    for i, row in ipairs(view.sockets) do
        local y = row - 0.5
        local last = flow.dist[indexOf(view, view.columns, row)] or 0

        drawLine(view, frame, { { view.columns, y }, { view.columns + 0.6, y } }, width, lit[i] and COLOR_LIVE or COLOR_DEAD, true, lit[i] and { last + 0.5, last + 1.1 } or nil)
    end

    drawQueue(view, frame)

    local port = corner + surface.right * ( -0.6 * size ) - surface.up * ( portY * size )

    frame:Circle(port, surface.right, surface.up, size * 0.16, width * 0.5, COLOR_LIVE, 16)
    frame:Glow(port, size * ( 0.7 + pulse * 0.15 ), COLOR_LIVE)
    frame:Glow(port, size * 0.25, COLOR_WHITE)
    frame:Icon(port - surface.right * ( size * ICON_OFFSET ), "bolt", size * ICON_SIZE, COLOR_LIVE)

    for i, row in ipairs(view.sockets) do
        local y = row - 0.5
        local bolt = corner + surface.right * ( ( view.columns + 0.6 ) * size ) - surface.up * ( y * size )
        local iconAt = bolt + surface.right * ( size * ICON_OFFSET )

        frame:Circle(bolt, surface.right, surface.up, size * 0.2, width * 0.5, COLOR_WHITE, 16)

        if ( lit[i] ) then
            frame:Circle(bolt, surface.right, surface.up, size * 0.1, width * 0.6, COLOR_LIVE, 10)
            frame:Glow(bolt, size * 1.1, COLOR_LIVE)
            frame:Glow(bolt, size * 0.3, COLOR_WHITE)
            frame:Icon(iconAt, "check", size * ICON_SIZE, frame.colors.green)
        else
            frame:Circle(bolt, surface.right, surface.up, size * 0.1, width * 0.6, COLOR_ALARM, 10)
            frame:Glow(bolt, size * ( 0.45 + pulse * 0.3 ), ColorAlpha(COLOR_ALARM, 140 + pulse * 115))
            frame:Icon(iconAt, "plug", size * ICON_SIZE, ColorAlpha(frame.colors.amber, 170 + pulse * 85))
        end
    end

    if ( view.aimX and !view.bComplete ) then
        local aim = corner + surface.right * ( view.aimX * size ) - surface.up * ( view.aimY * size )
        local radius = ( tonumber(view.scan) or SCAN_DEFAULT ) * size

        frame:Circle(aim, surface.right, surface.up, radius, width * SCAN_OUTLINE_WIDTH, ColorAlpha(COLOR_LIVE, SCAN_OUTLINE_ALPHA), 48)
        frame:Glow(aim, width * 1.5, ColorAlpha(COLOR_LIVE, 120))
    end

    if ( view.held ) then
        drawTether(view, frame, size, corner)
    end
end

marauth.puzzle:RegisterType("wire_routing", TYPE)
