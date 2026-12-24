--- The hologram a puzzle is drawn as: a translucent blue ball inside a faint wire shell, a bright ringed core at its centre, a cone of light from the device that projects it, and the glowing beams, spokes, sprites and line-art glyphs every type builds its pieces from. It also plays the hologram's own moments: building up when it opens, bursting red on a mistake, collapsing into rings of light when solved and breaking apart when failed.
---@realm client
marauth.puzzle = marauth.puzzle or {}
marauth.puzzle.frame = marauth.puzzle.frame or {}

local FRAME = marauth.puzzle.frame
FRAME.__index = FRAME

local vector = marauth.puzzle.vector

-- Share of the sphere's radius the core fills, and the share a spoke starts from.
local CORE_SHARE = 0.26

-- Seconds the hologram takes to build up, the delay before the first piece shows and the gap between two pieces.
local INTRO_TIME = 0.9
local PIECE_DELAY = 0.35
local PIECE_GAP = 0.07
local PIECE_FADE = 0.25

-- Seconds a mistake's red burst lasts, and seconds the solved and failed endings play for.
local FLASH_TIME = 0.7
local SOLVED_TIME = 1.8
local FAILED_TIME = 1.7

-- Rays in a red burst, and the bubbles of light a solved hologram gives off.
local BURST_RAYS = 72
local SOLVED_PULSES = 3

-- Latitude circles of the ringed shell.
local SHELL_RINGS = 9

-- A neon tube's layers as multiples of its width: the dark shadow under it, its halo and its hot core; how dark the shadow gets, how strong the halo is and how near white the core runs.
local TUBE_SHADE = 3
local TUBE_HALO = 3.2
local TUBE_CORE = 0.32
local TUBE_SHADE_STRENGTH = 0.55
local TUBE_HALO_SHARE = 0.4
local TUBE_CORE_WHITE = 0.7

-- How strongly the sprites of a trail add up: each is weighted by the length of line it stands for over its size, times this.
local TRAIL_DENSITY = 2.5

-- Every glowing line the kit draws is this many times the width a type asks for, so the pieces read at arm's length without each type restating its sizes.
local LINE_SCALE = 1.6

-- Fewest segments a circle or a ring on the surface is drawn with, and the radians of arc one segment of a surface arc covers, so nothing round reads as a polygon.
local MIN_SEGMENTS = 40
local ARC_STEP = 0.035

-- A glyph's stroke width as a share of its size, and how dark the disc that lifts it off the bright ball gets.
local GLYPH_STROKE = 0.11
local GLYPH_BACKING = 0.6

-- Seconds one turn of the core's dashed ring takes.
local CORE_SPIN = 6

local COLOR_BLUE = Color(40, 110, 255)
local COLOR_CYAN = Color(70, 220, 255)
local COLOR_ICE = Color(140, 205, 255)
local COLOR_TEAL = Color(40, 255, 215)
local COLOR_WHITE = Color(255, 255, 255)
local COLOR_RED = Color(255, 45, 60)
local COLOR_WARM = Color(255, 205, 150)
local COLOR_HELD = Color(255, 200, 60)
local COLOR_AMBER = Color(255, 150, 30)
local COLOR_GREEN = Color(90, 255, 150)

--- The hologram's palette, for types to draw their pieces in. Blue and cyan are the hologram itself; teal marks what the player works with, amber what wants attention, green what is done and red what hurts.
FRAME.colors = {
    blue = COLOR_BLUE,
    cyan = COLOR_CYAN,
    ice = COLOR_ICE,
    teal = COLOR_TEAL,
    white = COLOR_WHITE,
    red = COLOR_RED,
    warm = COLOR_WARM,
    held = COLOR_HELD,
    amber = COLOR_AMBER,
    green = COLOR_GREEN,
}

local materials

--- Returns the hologram's materials, made on first use so nothing is bound before the material system is ready.
---@return table materials `glow`, `beam` and `line`.
local function getMaterials()
    if ( materials ) then return materials end

    materials = {
        glow = CreateMaterial("marauth_puzzle_glow", "UnlitGeneric", {
            ["$basetexture"] = "sprites/light_glow02",
            ["$additive"] = 1,
            ["$vertexcolor"] = 1,
            ["$vertexalpha"] = 1,
            ["$nocull"] = 1,
            ["$ignorez"] = 1,
        }),
        beam = CreateMaterial("marauth_puzzle_beam", "UnlitGeneric", {
            ["$basetexture"] = "sprites/laser",
            ["$additive"] = 1,
            ["$vertexcolor"] = 1,
            ["$vertexalpha"] = 1,
            ["$nocull"] = 1,
            ["$ignorez"] = 1,
        }),
        wire = CreateMaterial("marauth_puzzle_wire", "UnlitGeneric", {
            ["$basetexture"] = "sprites/light_glow02",
            ["$additive"] = 1,
            ["$vertexcolor"] = 1,
            ["$vertexalpha"] = 1,
            ["$nocull"] = 1,
            ["$ignorez"] = 1,
        }),
        line = CreateMaterial("marauth_puzzle_line", "UnlitGeneric", {
            ["$basetexture"] = "color/white",
            ["$additive"] = 1,
            ["$vertexcolor"] = 1,
            ["$vertexalpha"] = 1,
            ["$nocull"] = 1,
            ["$ignorez"] = 1,
        }),
    }

    return materials
end

--- Returns a colour at a share of its own alpha.
---@param color Color
---@param share number
---@return Color faded
local function faded(color, share)
    return Color(color.r, color.g, color.b, math.Clamp(( color.a or 255 ) * share, 0, 255))
end

--- Returns the colour a share of the way from one colour to another, at an alpha of its own.
---@param from Color
---@param to Color
---@param share number
---@param alpha number
---@return Color mixed
local function mixed(from, to, share, alpha)
    return Color(Lerp(share, from.r, to.r), Lerp(share, from.g, to.g), Lerp(share, from.b, to.b), alpha)
end

--- Builds the wire shell: an icosahedron split twice and pushed out to the unit sphere, as its points and the pairs of points each edge joins.
---@return table points
---@return table edges
local function buildShell()
    local ratio = ( 1 + math.sqrt(5) ) * 0.5
    local points = {}
    local faces = {
        { 1, 12, 6 }, { 1, 6, 2 }, { 1, 2, 8 }, { 1, 8, 11 }, { 1, 11, 12 },
        { 2, 6, 10 }, { 6, 12, 5 }, { 12, 11, 3 }, { 11, 8, 7 }, { 8, 2, 9 },
        { 4, 10, 5 }, { 4, 5, 3 }, { 4, 3, 7 }, { 4, 7, 9 }, { 4, 9, 10 },
        { 5, 10, 6 }, { 3, 5, 12 }, { 7, 3, 11 }, { 9, 7, 8 }, { 10, 9, 2 },
    }

    for _, corner in ipairs({
        { -1, ratio, 0 }, { 1, ratio, 0 }, { -1, -ratio, 0 }, { 1, -ratio, 0 },
        { 0, -1, ratio }, { 0, 1, ratio }, { 0, -1, -ratio }, { 0, 1, -ratio },
        { ratio, 0, -1 }, { ratio, 0, 1 }, { -ratio, 0, -1 }, { -ratio, 0, 1 },
    }) do
        points[#points + 1] = vector.Normalize(corner)
    end

    local middles = {}

    local function middle(a, b)
        local key = math.min(a, b) * 1000 + math.max(a, b)
        if ( middles[key] ) then return middles[key] end

        local first, second = points[a], points[b]
        points[#points + 1] = vector.Normalize({ first[1] + second[1], first[2] + second[2], first[3] + second[3] })
        middles[key] = #points

        return #points
    end

    for _ = 1, 2 do
        local split = {}

        for _, face in ipairs(faces) do
            local a = middle(face[1], face[2])
            local b = middle(face[2], face[3])
            local c = middle(face[3], face[1])

            split[#split + 1] = { face[1], a, c }
            split[#split + 1] = { face[2], b, a }
            split[#split + 1] = { face[3], c, b }
            split[#split + 1] = { a, b, c }
        end

        faces = split
    end

    local edges = {}
    local seen = {}

    for _, face in ipairs(faces) do
        for i = 1, 3 do
            local a, b = face[i], face[i % 3 + 1]
            local key = math.min(a, b) * 1000 + math.max(a, b)
            if ( !seen[key] ) then
                seen[key] = true
                edges[#edges + 1] = { a, b }
            end
        end
    end

    return points, edges
end

local SHELL_POINTS, SHELL_EDGES = buildShell()

--- Builds the directions a burst's rays fly out on, spread evenly over the sphere.
---@return table directions
local function buildBurst()
    local directions = {}
    local turn = math.pi * ( 3 - math.sqrt(5) )

    for i = 1, BURST_RAYS do
        local z = 1 - ( i - 0.5 ) / BURST_RAYS * 2
        local radius = math.sqrt(math.max(0, 1 - z * z))

        directions[i] = { math.cos(turn * i) * radius, math.sin(turn * i) * radius, z }
    end

    return directions
end

local BURST_DIRECTIONS = buildBurst()

--- Adds the strokes of a circle to a glyph.
---@param strokes table
---@param x number
---@param y number
---@param radius number
---@param segments number
local function glyphCircle(strokes, x, y, radius, segments)
    for i = 1, segments do
        local from = ( i - 1 ) / segments * math.pi * 2
        local to = i / segments * math.pi * 2

        strokes[#strokes + 1] = { x + math.cos(from) * radius, y + math.sin(from) * radius, x + math.cos(to) * radius, y + math.sin(to) * radius }
    end
end

--- Adds a circuit trace to a glyph: a run straight out from a circle, a bend along the horizontal, and a small pad at its end.
---@param strokes table
---@param x number Centre of the circle the trace leaves.
---@param y number
---@param angle number Radians the trace leaves at.
---@param start number Radius it starts at.
---@param length number
---@param bend number Length of the bend; 0 for none.
local function glyphTrace(strokes, x, y, angle, start, length, bend)
    local cosine, sine = math.cos(angle), math.sin(angle)
    local fromX, fromY = x + cosine * start, y + sine * start
    local midX, midY = x + cosine * ( start + length ), y + sine * ( start + length )
    local endX = midX + ( cosine >= 0 and bend or -bend )

    strokes[#strokes + 1] = { fromX, fromY, midX, midY }

    if ( bend > 0 ) then
        strokes[#strokes + 1] = { midX, midY, endX, midY }
    end

    glyphCircle(strokes, endX, midY, 0.05, 6)
end

--- Adds a polyline to a glyph, closed back to its first point when asked.
---@param strokes table
---@param points table List of `{ x, y }`.
---@param bClosed? boolean
local function glyphLine(strokes, points, bClosed)
    for i = 1, #points - 1 do
        strokes[#strokes + 1] = { points[i][1], points[i][2], points[i + 1][1], points[i + 1][2] }
    end

    if ( bClosed ) then
        strokes[#strokes + 1] = { points[#points][1], points[#points][2], points[1][1], points[1][2] }
    end
end

--- Adds an arc of a circle to a glyph, from one angle to another in radians.
---@param strokes table
---@param x number
---@param y number
---@param radius number
---@param from number
---@param to number
---@param segments number
local function glyphArc(strokes, x, y, radius, from, to, segments)
    for i = 1, segments do
        local a = from + ( to - from ) * ( i - 1 ) / segments
        local b = from + ( to - from ) * i / segments

        strokes[#strokes + 1] = { x + math.cos(a) * radius, y + math.sin(a) * radius, x + math.cos(b) * radius, y + math.sin(b) * radius }
    end
end

--- Builds the line-art glyphs a point on the sphere can carry, as strokes `{ x1, y1, x2, y2 }` in a square from -1 to 1: the key, a keyhole head on a toothed stem with circuit traces fanning out; the lock, a keyhole ringed by traces; and the plain icons that say what a piece is for (`node`, `bolt` for power, `plug` for where power must reach, `warning` for a trap, `target` for a goal, `rotate` for a piece that turns, `arrow` for a way to go, `check`, `cross`, `wrench` and `eye`).
---@return table glyphs
local function buildGlyphs()
    local key = {}
    glyphCircle(key, 0, 0.3, 0.26, 24)
    glyphCircle(key, 0, 0.34, 0.07, 12)
    key[#key + 1] = { 0, 0.27, 0, 0.14 }
    key[#key + 1] = { 0, 0.04, 0, -0.9 }
    key[#key + 1] = { 0, -0.62, 0.2, -0.62 }
    key[#key + 1] = { 0, -0.8, 0.26, -0.8 }
    key[#key + 1] = { 0, -0.9, 0.16, -0.9 }

    for _, angle in ipairs({ 0.15, 0.6, 1.1, 2.04, 2.54, 2.99, 3.5, -0.36 }) do
        glyphTrace(key, 0, 0.3, angle, 0.3, 0.28, 0.2)
    end

    local lock = {}
    glyphCircle(lock, 0, 0, 0.32, 24)
    glyphCircle(lock, 0, 0.08, 0.09, 12)
    lock[#lock + 1] = { -0.05, 0.01, -0.09, -0.2 }
    lock[#lock + 1] = { 0.05, 0.01, 0.09, -0.2 }
    lock[#lock + 1] = { -0.09, -0.2, 0.09, -0.2 }

    for i = 0, 9 do
        glyphTrace(lock, 0, 0, i / 10 * math.pi * 2 + 0.2, 0.37, 0.24 + ( i % 3 ) * 0.08, ( i % 2 ) * 0.18)
    end

    local node = {}
    glyphCircle(node, 0, 0, 0.5, 24)
    glyphCircle(node, 0, 0, 0.2, 12)

    local bolt = {}
    glyphLine(bolt, { { 0.15, 0.9 }, { -0.4, -0.05 }, { 0.02, -0.05 }, { -0.15, -0.9 }, { 0.42, 0.12 }, { 0, 0.12 } }, true)

    local plug = {}
    glyphLine(plug, { { -0.38, -0.1 }, { 0.38, -0.1 }, { 0.38, 0.45 }, { -0.38, 0.45 } }, true)
    plug[#plug + 1] = { -0.17, 0.45, -0.17, 0.85 }
    plug[#plug + 1] = { 0.17, 0.45, 0.17, 0.85 }
    glyphLine(plug, { { 0, -0.1 }, { 0, -0.45 }, { -0.3, -0.85 } })

    local warning = {}
    glyphLine(warning, { { 0, 0.85 }, { 0.85, -0.65 }, { -0.85, -0.65 } }, true)
    warning[#warning + 1] = { 0, 0.42, 0, -0.18 }
    glyphCircle(warning, 0, -0.4, 0.05, 8)

    local target = {}
    glyphCircle(target, 0, 0, 0.62, 28)
    glyphCircle(target, 0, 0, 0.24, 16)

    for _, side in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
        target[#target + 1] = { side[1] * 0.45, side[2] * 0.45, side[1] * 0.92, side[2] * 0.92 }
    end

    local rotate = {}
    glyphArc(rotate, 0, 0, 0.6, math.rad(70), math.rad(380), 24)
    local tipX, tipY = math.cos(math.rad(380)) * 0.6, math.sin(math.rad(380)) * 0.6
    glyphLine(rotate, { { tipX + 0.29, tipY - 0.21 }, { tipX, tipY }, { tipX - 0.09, tipY - 0.35 } })

    local arrow = {}
    arrow[#arrow + 1] = { 0, -0.85, 0, 0.85 }
    glyphLine(arrow, { { -0.45, 0.4 }, { 0, 0.85 }, { 0.45, 0.4 } })

    local check = {}
    glyphLine(check, { { -0.65, 0.02 }, { -0.18, -0.48 }, { 0.68, 0.55 } })

    local cross = {}
    cross[#cross + 1] = { -0.6, -0.6, 0.6, 0.6 }
    cross[#cross + 1] = { -0.6, 0.6, 0.6, -0.6 }

    local wrench = {}
    glyphArc(wrench, 0.38, 0.38, 0.34, math.rad(105), math.rad(345), 16)
    glyphLine(wrench, { { 0.38 + math.cos(math.rad(105)) * 0.34, 0.38 + math.sin(math.rad(105)) * 0.34 }, { 0.3, 0.42 }, { 0.42, 0.3 }, { 0.38 + math.cos(math.rad(345)) * 0.34, 0.38 + math.sin(math.rad(345)) * 0.34 } })
    glyphLine(wrench, { { 0.2, 0.06 }, { -0.68, -0.82 }, { -0.82, -0.68 }, { 0.06, 0.2 } })

    local eye = {}
    glyphArc(eye, 0, -0.55, 0.95, math.rad(35), math.rad(145), 14)
    glyphArc(eye, 0, 0.55, 0.95, math.rad(215), math.rad(325), 14)
    glyphCircle(eye, 0, 0, 0.22, 14)

    return {
        key = key,
        lock = lock,
        node = node,
        bolt = bolt,
        plug = plug,
        warning = warning,
        target = target,
        rotate = rotate,
        arrow = arrow,
        check = check,
        cross = cross,
        wrench = wrench,
        eye = eye,
    }
end

local GLYPHS = buildGlyphs()

--- Returns the world direction of a sphere-space direction.
---@param direction table
---@return Vector world
function FRAME:WorldDirection(direction)
    local basis = self.session.basis

    return basis[1] * direction[1] + basis[2] * direction[2] + basis[3] * direction[3]
end

--- Returns how far a piece has faded in, from 0 to 1. Pieces show one after another as the hologram builds up, in the order given.
---@param order? number The piece's place in the build-up, from 0.
---@return number share
function FRAME:Appear(order)
    return math.Clamp(( self.age - PIECE_DELAY - ( order or 0 ) * PIECE_GAP ) / PIECE_FADE, 0, 1)
end

--- Draws a soft glow at a world position.
---@param position Vector
---@param size number Width in units.
---@param color Color
function FRAME:Glow(position, size, color)
    render.SetMaterial(getMaterials().glow)
    render.DrawSprite(position, size, size, color)
end

--- Draws a glowing beam between two world positions.
---@param from Vector
---@param to Vector
---@param width number
---@param color Color
function FRAME:Beam(from, to, width, color)
    render.SetMaterial(getMaterials().beam)
    render.DrawBeam(from, to, width * LINE_SCALE, 0, 1, color)
end

--- Draws a blade trail through a list of world positions, head first: full width and strength at its head, tapering to a point and fading out at its tail.
---@param points table List of `Vector`, from the head back.
---@param width number Width at the head.
---@param color Color
function FRAME:Blade(points, width, color)
    local count = #points
    if ( count < 2 ) then return end

    render.SetMaterial(getMaterials().beam)
    render.StartBeam(count)

    for i = 1, count do
        local share = 1 - ( i - 1 ) / ( count - 1 )
        render.AddBeam(points[i], width * LINE_SCALE * share, ( i - 1 ) / ( count - 1 ), faded(color, share))
    end

    render.EndBeam()
end

--- Draws a soft glowing line through a list of world positions, bright along its middle and fading to its edges over its whole width, each point at its own share of the colour's strength.
---@param points table List of `Vector`.
---@param width number
---@param color Color
---@param shares? table A share from 0 to 1 for each point; full strength when omitted.
function FRAME:Path(points, width, color, shares)
    local count = #points
    if ( count < 2 ) then return end

    render.SetMaterial(getMaterials().wire)
    render.StartBeam(count)

    for i = 1, count do
        render.AddBeam(points[i], width, 0.5, shares and faded(color, shares[i]) or color)
    end

    render.EndBeam()
end

--- Returns the length of line each point of a list stands for: half the way to each neighbour.
---@param points table List of `Vector`.
---@return table weights
local function pointWeights(points)
    local weights = {}
    local count = #points

    for i = 1, count do
        local before = ( i > 1 ) and points[i]:Distance(points[i - 1]) or 0
        local after = ( i < count ) and points[i]:Distance(points[i + 1]) or 0

        weights[i] = ( before + after ) * 0.5
    end

    return weights
end

--- Draws a soft glow along a list of world positions as overlapping sprites, which a tight bend cannot fold the way it folds a wide beam. Each sprite is weighted by the length of line it stands for, so the glow stays even however the points are spaced.
---@param points table List of `Vector`.
---@param size number The glow's width.
---@param color Color
---@param shares? table A share from 0 to 1 for each point; full strength when omitted.
function FRAME:Trail(points, size, color, shares)
    local weights = pointWeights(points)
    local alpha = color.a or 255

    render.SetMaterial(getMaterials().glow)

    for i, point in ipairs(points) do
        local share = ( shares and shares[i] or 1 ) * math.min(1, weights[i] / size * TRAIL_DENSITY)
        if ( share > 0 ) then
            render.DrawSprite(point, size, size, Color(color.r, color.g, color.b, alpha * share))
        end
    end
end

--- Darkens what lies behind a soft line through a list of world positions, most along its middle, so a glow drawn over it stands out against a bright wall. Drawn as overlapping sprites, like `Trail`.
---@param points table List of `Vector`.
---@param width number
---@param strength number How dark the middle gets, from 0 to 1.
---@param shares? table A share from 0 to 1 for each point; full strength when omitted.
function FRAME:Shade(points, width, strength, shares)
    local weights = pointWeights(points)

    render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD)
    render.SetMaterial(getMaterials().glow)

    for i, point in ipairs(points) do
        local value = 255 * strength * ( shares and shares[i] or 1 ) * math.min(1, weights[i] / width * TRAIL_DENSITY)
        if ( value > 0 ) then
            render.DrawSprite(point, width, width, Color(value, value, value, 255))
        end
    end

    render.OverrideBlend(false)
end

--- Draws only the shadow a neon tube of a width casts.
---@param points table List of `Vector`.
---@param width number The tube's width.
---@param shares? table
function FRAME:TubeShade(points, width, shares)
    self:Shade(points, width * TUBE_SHADE, TUBE_SHADE_STRENGTH, shares)
end

--- Draws a neon tube through a list of world positions: a soft shadow that lifts it off the wall, a wide halo in its colour, the tube and a hot core run near white, each point at its own share of strength.
---@param points table List of `Vector`.
---@param width number
---@param color Color
---@param shares? table A share from 0 to 1 for each point; full strength when omitted.
---@param bNoShade? boolean Leave the shadow out, for a caller that shades every tube first so no shadow falls across another tube's glow.
function FRAME:Tube(points, width, color, shares, bNoShade)
    if ( !bNoShade ) then
        self:TubeShade(points, width, shares)
    end

    self:Trail(points, width * TUBE_HALO, faded(color, TUBE_HALO_SHARE), shares)
    self:Path(points, width, color, shares)
    self:Path(points, width * TUBE_CORE, mixed(color, COLOR_WHITE, TUBE_CORE_WHITE, color.a or 255), shares)
end

--- Draws a fan of thin strings from one world position to points round a circle, bright at the circle and faint at the source.
---@param origin Vector
---@param center Vector The circle's centre.
---@param right Vector
---@param up Vector
---@param radius number
---@param count number
---@param color Color
function FRAME:Fan(origin, center, right, up, radius, count, color)
    render.SetMaterial(getMaterials().line)
    mesh.Begin(MATERIAL_LINES, count)

    for i = 1, count do
        local angle = i / count * math.pi * 2

        mesh.Position(origin)
        mesh.Color(255, 255, 255, 40)
        mesh.AdvanceVertex()
        mesh.Position(center + right * ( math.cos(angle) * radius ) + up * ( math.sin(angle) * radius ))
        mesh.Color(color.r, color.g, color.b, 200)
        mesh.AdvanceVertex()
    end

    mesh.End()
end

--- Draws a glowing circle in the plane of two world axes.
---@param center Vector
---@param right Vector
---@param up Vector
---@param radius number
---@param width number
---@param color Color
---@param segments? number
function FRAME:Circle(center, right, up, radius, width, color, segments)
    local count = math.max(segments or MIN_SEGMENTS, MIN_SEGMENTS)

    render.SetMaterial(getMaterials().beam)
    render.StartBeam(count + 1)

    for i = 0, count do
        local angle = i / count * math.pi * 2
        render.AddBeam(center + right * ( math.cos(angle) * radius ) + up * ( math.sin(angle) * radius ), width * LINE_SCALE, i / count, color)
    end

    render.EndBeam()
end

--- Draws a glowing circle that faces the player.
---@param center Vector
---@param radius number
---@param width number
---@param color Color
---@param segments? number
function FRAME:FacingCircle(center, radius, width, color, segments)
    self:Circle(center, self.viewRight, self.viewUp, radius, width, color, segments)
end

--- Draws a glowing point on the sphere: a hot centre inside a wider halo.
---@param direction table
---@param size number Radius of the hot centre in units.
---@param color Color
---@param lift? number
function FRAME:DrawPoint(direction, size, color, lift)
    local position = self:ToWorld(direction, lift)

    self:Glow(position, size * 7, color)
    self:Glow(position, size * 2.5, faded(COLOR_WHITE, ( color.a or 255 ) / 255))
end

--- Draws a soft glow on the sphere.
---@param direction table
---@param size number Width in units.
---@param color Color
---@param lift? number
function FRAME:DrawGlow(direction, size, color, lift)
    self:Glow(self:ToWorld(direction, lift), size, color)
end

--- Draws a glowing circle on the surface around a direction, `angle` radians across its radius.
---@param direction table
---@param angle number
---@param color Color
---@param segments? number
---@param width? number
---@param lift? number
function FRAME:DrawRing(direction, angle, color, segments, width, lift)
    local helper = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local axis = vector.Normalize(vector.Cross(direction, helper))
    local edge = vector.Rotate(direction, axis, angle)
    local count = math.max(segments or MIN_SEGMENTS, MIN_SEGMENTS)

    render.SetMaterial(getMaterials().beam)
    render.StartBeam(count + 1)

    for i = 0, count do
        render.AddBeam(self:ToWorld(vector.Rotate(edge, direction, i / count * math.pi * 2), lift or 1.01), ( width or 0.09 ) * LINE_SCALE, i / count, color)
    end

    render.EndBeam()
end

--- Draws the short great-circle arc between two directions as a glowing line.
---@param from table
---@param to table
---@param color Color
---@param lift? number
---@param width? number
function FRAME:DrawArc(from, to, color, lift, width)
    local count = math.max(2, math.ceil(vector.Angle(from, to) / ARC_STEP))

    render.SetMaterial(getMaterials().beam)
    render.StartBeam(count + 1)

    for i = 0, count do
        render.AddBeam(self:ToWorld(vector.Slerp(from, to, i / count), lift or 1.01), ( width or 0.09 ) * LINE_SCALE, i / count, color)
    end

    render.EndBeam()
end

--- Draws a cross on the surface at a direction, `angle` radians from its centre to each tip.
---@param direction table
---@param angle number
---@param color Color
function FRAME:DrawCross(direction, angle, color)
    local helper = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local first = vector.Normalize(vector.Cross(direction, helper))
    local second = vector.Cross(direction, first)

    for _, axis in ipairs({ first, second }) do
        self:DrawArc(vector.Rotate(direction, axis, angle), vector.Rotate(direction, axis, -angle), color)
    end
end

--- Draws a straight glowing line through the hologram between two directions, each at its own share of the radius.
---@param from table
---@param to table
---@param color Color
---@param width? number
---@param fromLift? number
---@param toLift? number
function FRAME:DrawChord(from, to, color, width, fromLift, toLift)
    self:Beam(self:ToWorld(from, fromLift), self:ToWorld(to, toLift), width or 0.12, color)
end

--- Draws a spoke: a glowing line from the core out to a direction.
---@param direction table
---@param color Color
---@param width? number
---@param lift? number Share of the radius the spoke ends at.
---@param grown? number Share of its length the spoke has grown to, from 0 to 1.
function FRAME:DrawSpoke(direction, color, width, lift, grown)
    local reach = CORE_SHARE + ( ( lift or 1 ) - CORE_SHARE ) * ( grown or 1 )

    self:Beam(self:ToWorld(direction, CORE_SHARE), self:ToWorld(direction, reach), width or 0.12, color)
end

--- Draws the tip a hazard's spoke ends in: a small disc standing on the spoke, seen as a ring with a hot centre.
---@param direction table
---@param size number Radius in units.
---@param color Color
---@param lift? number
function FRAME:DrawTip(direction, size, color, lift)
    local helper = math.abs(direction[3]) < 0.9 and { 0, 0, 1 } or { 1, 0, 0 }
    local first = vector.Normalize(vector.Cross(direction, helper))
    local second = vector.Cross(direction, first)
    local position = self:ToWorld(direction, lift)

    self:Circle(position, self:WorldDirection(first), self:WorldDirection(second), size, size * 0.5, color, 10)
    self:Glow(position, size * 3, color)
end

--- Paints a glyph flat on the screen, for the legend under the hint: every stroke as a thick bar, over a faint wider bar in the same colour.
---@realm client
---@param kind string
---@param x number Centre X.
---@param y number Centre Y.
---@param size number Half the glyph's height in pixels.
---@param color Color
function marauth.puzzle:DrawGlyph2D(kind, x, y, size, color)
    local strokes = GLYPHS[kind]
    if ( !strokes ) then return end

    local width = math.max(1.5, size * GLYPH_STROKE * 1.4)

    draw.NoTexture()

    for pass = 1, 2 do
        local passWidth = pass == 1 and width * 2.4 or width
        surface.SetDrawColor(color.r, color.g, color.b, ( color.a or 255 ) * ( pass == 1 and 0.25 or 1 ))

        for i = 1, #strokes do
            local stroke = strokes[i]
            local x1, y1 = x + stroke[1] * size, y - stroke[2] * size
            local x2, y2 = x + stroke[3] * size, y - stroke[4] * size
            local length = math.sqrt(( x2 - x1 ) ^ 2 + ( y2 - y1 ) ^ 2)

            surface.DrawTexturedRectRotated(( x1 + x2 ) * 0.5, ( y1 + y2 ) * 0.5, length + passWidth * 0.5, passWidth, math.deg(math.atan2(-( y2 - y1 ), x2 - x1)))
        end
    end
end

--- Returns whether a glyph of that name exists.
---@param kind string
---@return boolean bExists
function FRAME:HasGlyph(kind)
    return GLYPHS[kind] != nil
end

--- Draws a line-art glyph that faces the player at a world position: a darkened disc that lifts it off the bright ball, a soft glow in its colour, then every stroke as a glowing tube with a near-white core.
---@param position Vector
---@param kind string One of the glyphs `buildGlyphs` makes.
---@param size number Half the glyph's height in units.
---@param color Color
function FRAME:Icon(position, kind, size, color)
    local strokes = GLYPHS[kind]
    if ( !strokes ) then return end

    local alpha = ( color.a or 255 ) / 255
    local right = self.viewRight * size
    local up = self.viewUp * size
    local width = size * GLYPH_STROKE * LINE_SCALE
    local core = mixed(color, COLOR_WHITE, 0.55, color.a or 255)

    render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE_MINUS_SRC_COLOR, BLENDFUNC_ADD)
    render.SetMaterial(getMaterials().glow)
    local shade = 255 * GLYPH_BACKING * alpha
    render.DrawSprite(position, size * 3, size * 3, Color(shade, shade, shade, 255))
    render.OverrideBlend(false)

    self:Glow(position, size * 3.4, faded(color, 0.35))

    render.SetMaterial(getMaterials().beam)

    for i = 1, #strokes do
        local stroke = strokes[i]
        local from = position + right * stroke[1] + up * stroke[2]
        local to = position + right * stroke[3] + up * stroke[4]

        render.DrawBeam(from, to, width * 2.2, 0, 1, faded(color, 0.55))
        render.DrawBeam(from, to, width, 0, 1, core)
    end
end

--- Draws a line-art glyph that faces the player at a direction on the sphere: `key`, `lock`, `node`, `bolt`, `plug`, `warning`, `target`, `rotate`, `arrow`, `check`, `cross`, `wrench` or `eye`.
---@param direction table
---@param kind string
---@param size number Half the glyph's height in units.
---@param color Color
---@param lift? number
function FRAME:DrawGlyph(direction, kind, size, color, lift)
    self:Icon(self:ToWorld(direction, lift), kind, size, color)
end

--- Draws a ring of short spikes that faces the player round a world position, as an unsettled piece shows.
---@param position Vector
---@param inner number Radius the spikes start at, in units.
---@param outer number Radius they end at.
---@param count number
---@param color Color
---@param turn? number Radians the ring is turned by.
function FRAME:Starburst(position, inner, outer, count, color, turn)
    render.SetMaterial(getMaterials().beam)

    local width = math.max(0.04, ( outer - inner ) * 0.18) * LINE_SCALE

    for i = 1, count do
        local angle = i / count * math.pi * 2 + ( turn or 0 )
        local out = self.viewRight * math.cos(angle) + self.viewUp * math.sin(angle)
        local reach = ( i % 2 == 0 ) and outer or ( inner + ( outer - inner ) * 0.6 )

        render.DrawBeam(position + out * inner, position + out * reach, width, 0, 1, color)
    end
end

--- Starts a red burst from the core, as a mistake shows.
function FRAME:Flash()
    self.session.flashAt = RealTime()
end

--- Draws the cone of light from the device to the sphere it projects.
---@param frame table
---@param alpha number
---@param color Color
---@param bCone boolean Whether to draw the cone itself, or only the light at the device.
local function drawProjector(frame, alpha, color, bCone)
    local entity = frame.session.entity
    if ( !isentity(entity) or !IsValid(entity) ) then return end

    local apex = isfunction(entity.GetPuzzleSocket) and entity:GetPuzzleSocket() or entity:WorldSpaceCenter()
    local axis = frame.center - apex
    local distance = axis:Length()
    local radius = frame.radius

    frame:Glow(apex, radius * 0.9, faded(COLOR_WHITE, alpha / 255 * 0.8))
    frame:Glow(apex, radius * 1.6, faded(color, alpha / 255))

    if ( !bCone or distance < radius * 1.3 ) then return end

    axis:Normalize()

    local rimCenter = frame.center - axis * ( radius * radius / distance )
    local rimRadius = radius * math.sqrt(1 - ( radius * radius ) / ( distance * distance ))
    local right = axis:Cross(math.abs(axis.z) < 0.9 and vector_up or Vector(1, 0, 0))
    right:Normalize()

    local up = right:Cross(axis)
    local segments = 20
    local near = alpha * 0.45
    local far = alpha * 0.05

    render.SetMaterial(getMaterials().line)
    mesh.Begin(MATERIAL_TRIANGLES, segments)

    for i = 1, segments do
        local from = ( i - 1 ) / segments * math.pi * 2
        local to = i / segments * math.pi * 2

        mesh.Position(apex)
        mesh.Color(color.r, color.g, color.b, near)
        mesh.AdvanceVertex()
        mesh.Position(rimCenter + right * ( math.cos(from) * rimRadius ) + up * ( math.sin(from) * rimRadius ))
        mesh.Color(color.r, color.g, color.b, far)
        mesh.AdvanceVertex()
        mesh.Position(rimCenter + right * ( math.cos(to) * rimRadius ) + up * ( math.sin(to) * rimRadius ))
        mesh.Color(color.r, color.g, color.b, far)
        mesh.AdvanceVertex()
    end

    mesh.End()

    for i = 1, 7 do
        local angle = i / 7 * math.pi * 2 + frame.age * 0.2
        local rim = rimCenter + right * ( math.cos(angle) * rimRadius ) + up * ( math.sin(angle) * rimRadius )

        frame:Beam(apex, rim, 0.1, faded(color, alpha / 255 * 0.5))
    end
end

--- Draws the geodesic wire shell, brighter on the side that faces the player.
---@param frame table
---@param alpha number
---@param color Color
local function drawGeodesic(frame, alpha, color)
    local world = {}
    local shade = {}
    local toEye = frame.toEye

    for i = 1, #SHELL_POINTS do
        local direction = frame:WorldDirection(SHELL_POINTS[i])

        world[i] = frame.center + direction * frame.radius
        shade[i] = alpha * ( 0.35 + 0.65 * math.max(0, direction:Dot(toEye)) )
    end

    render.SetMaterial(getMaterials().line)
    mesh.Begin(MATERIAL_LINES, #SHELL_EDGES)

    for i = 1, #SHELL_EDGES do
        local edge = SHELL_EDGES[i]

        mesh.Position(world[edge[1]])
        mesh.Color(color.r, color.g, color.b, shade[edge[1]])
        mesh.AdvanceVertex()
        mesh.Position(world[edge[2]])
        mesh.Color(color.r, color.g, color.b, shade[edge[2]])
        mesh.AdvanceVertex()
    end

    mesh.End()
end

--- Draws the ringed shell: circles of latitude round the sphere's own upright axis.
---@param frame table
---@param alpha number
---@param color Color
local function drawLatitudes(frame, alpha, color)
    local basis = frame.session.basis
    local ringColor = faded(color, alpha / 255 * 2)
    local accentColor = faded(mixed(color, COLOR_CYAN, 0.6, 255), alpha / 255 * 2)

    for i = 1, SHELL_RINGS do
        local height = -1 + i / ( SHELL_RINGS + 1 ) * 2
        local radius = math.sqrt(1 - height * height) * frame.radius

        frame:Circle(frame.center + basis[3] * ( height * frame.radius ), basis[1], basis[2], radius, 0.05, i % 2 == 0 and accentColor or ringColor, 48)
    end
end

--- Draws the ball itself: the translucent fill, the wire shell in the type's style and the bright rim where the ball turns away from the player.
---@param frame table
---@param style string "geodesic", "rings" or "none".
---@param alpha number Share of full strength, from 0 to 1.
---@param tint number Share of red, from 0 to 1.
local function drawShell(frame, style, alpha, tint)
    local fill = mixed(COLOR_BLUE, COLOR_RED, tint, 46 * alpha)
    local wire = mixed(COLOR_ICE, COLOR_RED, tint, 255)

    if ( style == "none" ) then
        frame:FacingCircle(frame.center, frame.radius, 0.05, faded(wire, 0.12 * alpha), 48)
        return
    end

    render.SetColorMaterial()
    render.DrawSphere(frame.center, frame.radius, 40, 40, fill)
    render.DrawSphere(frame.center, frame.radius * 0.7, 32, 32, mixed(COLOR_CYAN, COLOR_RED, tint, 14 * alpha))

    if ( style == "rings" ) then
        drawLatitudes(frame, 40 * alpha, wire)
    else
        drawGeodesic(frame, 95 * alpha, wire)
    end

    frame:FacingCircle(frame.center, frame.radius, 0.14, faded(wire, 0.5 * alpha), 64)
    frame:FacingCircle(frame.center, frame.radius * 1.04, 0.05, faded(mixed(COLOR_CYAN, COLOR_RED, tint, 255), 0.25 * alpha), 64)
end

--- Draws the slow-turning dashed ring round the core: six short arcs that face the player, so the core reads as live machinery and not a still ball.
---@param frame table
---@param radius number
---@param color Color
local function drawCoreDashes(frame, radius, color)
    local turn = ( frame.age / CORE_SPIN ) * math.pi * 2

    render.SetMaterial(getMaterials().beam)

    for dash = 0, 5 do
        local from = turn + dash / 6 * math.pi * 2
        local count = 8

        render.StartBeam(count + 1)

        for i = 0, count do
            local angle = from + i / count * 0.55
            render.AddBeam(frame.center + frame.viewRight * ( math.cos(angle) * radius ) + frame.viewUp * ( math.sin(angle) * radius ), 0.07 * LINE_SCALE, i / count, color)
        end

        render.EndBeam()
    end
end

--- Draws the core: a bright ball ringed twice, with a white-hot centre that breathes.
---@param frame table
---@param alpha number Share of full strength, from 0 to 1.
---@param tint number Share of red, from 0 to 1.
---@param scale? number Share of its usual size.
local function drawCore(frame, alpha, tint, scale)
    local radius = frame.radius * CORE_SHARE * ( scale or 1 )
    local breath = 1 + math.sin(frame.age * 2.4) * 0.06
    local glow = mixed(COLOR_BLUE, COLOR_RED, tint, 255 * alpha)
    local ring = mixed(COLOR_ICE, COLOR_RED, tint, 200 * alpha)

    render.SetColorMaterial()
    render.DrawSphere(frame.center, radius, 20, 20, mixed(COLOR_BLUE, COLOR_RED, tint, 110 * alpha))

    frame:Glow(frame.center, radius * 5 * breath, glow)
    frame:FacingCircle(frame.center, radius, 0.12, ring, 48)
    frame:FacingCircle(frame.center, radius * 0.62, 0.08, faded(ring, 0.7), 40)
    drawCoreDashes(frame, radius * 1.3, mixed(COLOR_TEAL, COLOR_RED, tint, 170 * alpha))
    frame:Glow(frame.center, radius * 1.6 * breath, glow)
    frame:Glow(frame.center, radius * 0.8, faded(COLOR_WHITE, alpha))
end

--- Draws a red burst: rays flying out of the core, each ending in a dot.
---@param frame table
---@param share number How far the burst has run, from 0 to 1.
---@param reach number Share of the radius the rays fly to.
---@param count number Rays to draw.
local function drawBurst(frame, share, reach, count)
    local grown = math.min(1, share * 2.2)
    local alpha = 255 * math.Clamp(( 1 - share ) * 2, 0, 1)
    local color = faded(COLOR_RED, alpha / 255)
    local step = math.max(1, math.floor(BURST_RAYS / count))

    for i = 1, BURST_RAYS, step do
        local direction = BURST_DIRECTIONS[i]
        local length = CORE_SHARE + ( reach * ( 0.7 + ( i % 5 ) * 0.075 ) - CORE_SHARE ) * grown
        local tip = frame:ToWorld(direction, length)

        frame:Beam(frame:ToWorld(direction, CORE_SHARE), tip, 0.08, color)
        frame:Glow(tip, 0.5 + share * 1.2, color)
    end
end

--- Draws the cursor: the Alyx multitool's four-lobed amber reticle, slowly turning, tighter and faster while a piece is held. It rides the sphere, or floats on the player's aim for a type played in the air round it.
---@param frame table
---@param bHolding boolean
---@param bOnSphere boolean
local function drawCursor(frame, bHolding, bOnSphere)
    local color = bHolding and COLOR_WHITE or COLOR_HELD
    local position = bOnSphere and frame:ToWorld(frame.cursor, 1.02) or ( frame.eye + frame.aim * frame.eye:Distance(frame.center) )

    local radius = bHolding and 0.3 or 0.38
    local turn = frame.age * ( bHolding and 3 or 1.2 )

    frame:Glow(position, 1.3, faded(color, 0.9))
    frame:Glow(position, 0.3, faded(COLOR_WHITE, 0.9))

    for lobe = 0, 3 do
        local angle = turn + lobe * math.pi * 0.5
        local out = frame.viewRight * math.cos(angle) + frame.viewUp * math.sin(angle)

        frame:FacingCircle(position + out * ( radius * 0.62 ), radius * 0.42, 0.045, faded(color, 0.95), 24)
    end
end

--- Returns whether the player holds a piece of the open puzzle.
---@param session table
---@return boolean bHolding
local function isHolding(session)
    local definition = session.definition
    if ( isfunction(definition.IsHolding) ) then return definition:IsHolding(session.view) == true end

    return session.view.bHeld == true or session.view.held != nil
end

--- Draws the open hologram for one frame: the projector's cone, the ball, the core, the type's pieces once the ball has built up, a mistake's red burst and the cursor.
---@realm client
---@param frame table
function marauth.puzzle:DrawHologram(frame)
    local session = frame.session
    local definition = session.definition
    local build = math.Clamp(frame.age / INTRO_TIME, 0, 1)
    local flash = math.Clamp(( RealTime() - ( session.flashAt or -10 ) ) / FLASH_TIME, 0, 1)
    local tint = ( flash < 1 ) and ( 1 - flash ) or 0

    frame.radius = frame.baseRadius * ( 0.82 + 0.18 * math.sin(build * math.pi * 0.5) )

    local style = definition.shell or "geodesic"

    drawProjector(frame, 255 * build, mixed(COLOR_BLUE, COLOR_RED, tint, 255), style != "none")
    drawShell(frame, style, build, tint)

    if ( definition.bCore != false ) then
        drawCore(frame, math.min(1, build * 2), tint)
    end

    if ( frame.age >= PIECE_DELAY and isfunction(definition.Draw) ) then
        definition:Draw(session.view, frame)
    end

    if ( flash < 1 ) then
        drawBurst(frame, flash, 1.05, 24)
    end

    drawCursor(frame, isHolding(session), definition.bCursor != false)
end

--- Draws a closed hologram's ending for one frame. A solved one drops its pieces and gives off bubbles of light from the core; a failed one turns red, throws rays out of the core and breaks into red dots over the ball. A type with a `DrawEnding(view, frame, share, bSolved)` of its own draws that instead. Returns false once the ending has played out.
---@realm client
---@param frame table A frame built for the closed session.
---@param closing table `{ session, bSolved, at }`
---@return boolean bPlaying
function marauth.puzzle:DrawEnding(frame, closing)
    local elapsed = RealTime() - closing.at
    local duration = closing.bSolved and SOLVED_TIME or FAILED_TIME
    if ( elapsed >= duration ) then return false end

    local share = elapsed / duration
    local definition = closing.session.definition
    local style = definition.shell or "geodesic"

    if ( isfunction(definition.DrawEnding) ) then
        definition:DrawEnding(closing.session.view, frame, share, closing.bSolved)
        return true
    end

    if ( closing.bSolved ) then
        drawShell(frame, style, math.max(0, 1 - share * 4), 0)
        drawCore(frame, math.Clamp(( 1 - share ) * 3, 0, 1), 0, 1 + math.sin(math.min(1, share * 3) * math.pi) * 0.4)

        for i = 1, SOLVED_PULSES do
            local pulse = ( share - ( i - 1 ) * 0.2 ) / 0.55
            if ( pulse > 0 and pulse < 1 ) then
                local radius = frame.baseRadius * ( CORE_SHARE + ( 1 - CORE_SHARE ) * pulse )
                local alpha = 1 - pulse

                render.SetColorMaterial()
                render.DrawSphere(frame.center, radius, 24, 24, faded(COLOR_BLUE, 0.4 * alpha))
                frame:FacingCircle(frame.center, radius, 0.2, faded(COLOR_ICE, alpha), 40)
            end
        end

        return true
    end

    drawShell(frame, style, math.max(0, 0.5 - share), 1)
    drawCore(frame, math.Clamp(( 1 - share ) * 2, 0, 1), 1, 1 + share * 0.5)
    drawBurst(frame, math.min(1, share * 1.4), 1.3, BURST_RAYS)

    if ( share > 0.45 ) then
        local grown = ( share - 0.45 ) / 0.55
        local color = faded(COLOR_RED, math.Clamp(( 1 - grown ) * 3, 0, 1))

        for i = 1, BURST_RAYS do
            frame:Glow(frame:ToWorld(BURST_DIRECTIONS[i], 1), 0.6 + grown * 2.2, color)
        end
    end

    return true
end
