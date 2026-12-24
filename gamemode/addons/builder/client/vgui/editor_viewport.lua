local EDITOR = marauth.builder.editor
local ui = EDITOR.panelUI
local AXES = { "x", "y", "z" }
local DIRECTIONS = { x = Vector(1, 0, 0), y = Vector(0, 1, 0), z = Vector(0, 0, 1) }
local BASES = {
    top = { right = Vector(1, 0, 0), up = Vector(0, 1, 0), forward = Vector(0, 0, -1), u = "x", v = "y" },
    front = { right = Vector(1, 0, 0), up = Vector(0, 0, 1), forward = Vector(0, 1, 0), u = "x", v = "z" },
    side = { right = Vector(0, 1, 0), up = Vector(0, 0, 1), forward = Vector(-1, 0, 0), u = "y", v = "z" },
}
local EDGE_PAIRS = { { 1, 2 }, { 1, 3 }, { 1, 5 }, { 2, 4 }, { 2, 6 }, { 3, 4 }, { 3, 7 }, { 4, 8 }, { 5, 6 }, { 5, 7 }, { 6, 8 }, { 7, 8 } }
local FOV_WHEEL_STEP = 5
local REFERENCE_CELL = 512
local REFERENCE_LIMIT = 200000
local VISIBLE_EDGE_LIMIT = 3000
local REFERENCE_CANDIDATE_LIMIT = 16000
local REFERENCE_BUILD_BUDGET = 0.001
local REFERENCE_VIEW_BUDGET = 0.0005
local REFERENCE_BATCH_LIMIT = 256
local REFERENCE_CELL_LIMIT = 16
local REFERENCE_READ_CHUNK = 128
local BSP_VERTEX_BYTES = 12
local BSP_EDGE_BYTES = 4
local BSP_SURFEDGE_BYTES = 4
local BSP_FACE_BYTES = 56
local PICK_DISTANCE = 131072
local PERSPECTIVE_BOUNDS_DISTANCE_SQR = 4096 ^ 2
local PERSPECTIVE_OBJECT_BOUNDS_LIMIT = 128
local PERSPECTIVE_ZONE_BOUNDS_LIMIT = 64
local TARGET_FLAGS = bit.bor(2, 256, 4, 8)
local VIEW_BACKGROUND = Color(7, 7, 8)
local VIEW_BORDER = Color(46, 47, 50)
local VIEW_ACTIVE = Color(92, 156, 236)
local VIEW_MUTED = Color(140, 149, 156)
local GRID_MINOR = Color(30, 31, 33)
local GRID_MAJOR = Color(58, 60, 64)
local GRID_BLOCK = Color(122, 60, 10)
local GRID_ORIGIN = Color(0, 128, 128)
local GRID_BLOCK_UNITS = 1024
local GRID_MINIMUM_PIXELS = 12
local REFERENCE_COLOR = Color(96, 102, 110)
local SELECTED_COLOR = Color(255, 54, 46)
local SELECTED_FILL = Color(255, 54, 46, 26)
local BOUNDS_COLOR = Color(255, 225, 100)
local PREVIEW_COLOR = Color(245, 245, 245)
local ERROR_COLOR = Color(225, 111, 100)
local RECTANGLE_FILL = Color(92, 156, 236, 26)
local CROSSHAIR_COLOR = Color(255, 255, 255, 34)
local LABEL_PLATE = Color(0, 0, 0, 170)
local HANDLE_FILL = Color(244, 244, 244)
local HANDLE_EDGE = Color(0, 0, 0)
local TYPE_COLORS = ui.typeColors
local INACTIVE_COLORS = {}
local AXIS_COLORS = { x = Color(225, 100, 95), y = Color(110, 200, 130), z = Color(110, 155, 230) }
local ROTATION_RINGS = {}
local REVEAL_TIME = 0.42
local FLIGHT_TIME = 0.3
local HOVER_INTERVAL = 0.04
local CONTEXT_MENU_SLOP = 4
local DEPTH_AXES = { top = "z", front = "y", side = "x" }
local EFFECT_TIMES = { commit = 0.45, delete = 0.4, reject = 0.4, place = 0.5 }

for id, color in pairs(TYPE_COLORS) do
    INACTIVE_COLORS[id] = Color(color.r * 0.45, color.g * 0.45, color.b * 0.45)
end

for _, axis in ipairs(AXES) do
    local direction = DIRECTIONS[axis]
    local tangent = direction:Cross(axis == "z" and DIRECTIONS.y or DIRECTIONS.z):GetNormalized()
    local bitangent = direction:Cross(tangent)
    local offsets = {}

    for index = 0, 48 do
        local angle = index / 48 * math.pi * 2
        local cosine, sine = math.cos(angle), math.sin(angle)
        offsets[#offsets + 1] = tangent.x * cosine + bitangent.x * sine
        offsets[#offsets + 1] = tangent.y * cosine + bitangent.y * sine
        offsets[#offsets + 1] = tangent.z * cosine + bitangent.z * sine
    end

    ROTATION_RINGS[axis] = { tangent = tangent, bitangent = bitangent, offsets = offsets }
end

--- Intersects a world ray with a plane without requiring a dev-branch engine API.
---@param origin Vector
---@param direction Vector
---@param point Vector
---@param normal Vector
---@return Vector|nil
function EDITOR:RayPlane(origin, direction, point, normal)
    local denominator = normal:Dot(direction)
    if ( math.abs(denominator) < 0.000001 ) then
        return
    end

    local distance = normal:Dot(point - origin) / denominator
    if ( distance < 0 ) then
        return
    end

    return origin + direction * distance
end

--- Returns the squared pixel distance from a point to a projected segment.
---@return number
function EDITOR:SegmentDistance(x, y, first, last)
    local dx = last.x - first.x
    local dy = last.y - first.y
    local length = dx * dx + dy * dy
    local fraction = length > 0 and math.Clamp(((x - first.x) * dx + (y - first.y) * dy) / length, 0, 1) or 0

    return (x - first.x - dx * fraction) ^ 2 + (y - first.y - dy * fraction) ^ 2
end

--- Returns whether the NikNaks map reader has loaded.
---@return boolean
local function HasNikNaks()
    return NikNaks != nil and isfunction(NikNaks.Map) and NikNaks.BitBuffer != nil
end

--- Queues NikNaks map data once per map without scanning live world entities. NikNaks loads here, on first use, so players who never open the editor do not carry it.
function EDITOR:BeginReference()
    local bAvailable = HasNikNaks()
    if ( self.reference and self.reference.map == game.GetMap() and self.reference.format == 3 and (!self.reference.bMissing or !bAvailable) ) then
        return
    end

    if ( !bAvailable and file.Exists("includes/modules/niknaks.lua", "LUA") ) then
        pcall(require, "niknaks")
        bAvailable = HasNikNaks()
    end

    self.reference = { map = game.GetMap(), format = 3, stage = "map", edges = {}, indexes = { top = {}, front = {}, side = {} }, large = { top = {}, front = {}, side = {} }, seen = {}, seenSource = {}, vertexPool = {}, buffers = {}, bReady = false }
    local reference = self.reference
    if ( !bAvailable ) then
        reference.bMissing = true
        self:FinishReference("@builder.panel.reference.niknaks")
    end
end

--- Releases extraction buffers while keeping the immutable outline cache available.
function EDITOR:FinishReference(errorMessage)
    local reference = self.reference
    if ( errorMessage ) then
        reference.edges = {}
        reference.indexes = { top = {}, front = {}, side = {} }
        reference.large = { top = {}, front = {}, side = {} }
    end

    reference.bReady = true
    reference.error = errorMessage
    reference.stage = nil
    reference.bsp = nil
    reference.vertexPool = nil
    reference.vertexRaw = nil
    reference.edgeRaw = nil
    reference.surfRaw = nil
    reference.faceRaw = nil
    reference.buffers = nil
    reference.seen = nil
    reference.seenSource = nil
end

--- Reads one small independent NikNaks buffer without mutating the map's shared lump cursors.
function EDITOR:GetReferenceBuffer(reference, key, raw, index, stride)
    local block = math.floor(index / REFERENCE_READ_CHUNK)
    local state = reference.buffers[key]
    if ( !state ) then
        state = {}
        reference.buffers[key] = state
    end

    if ( state.block != block ) then
        local offset = block * REFERENCE_READ_CHUNK * stride
        state.buffer = NikNaks.BitBuffer(string.sub(raw, offset + 1, offset + REFERENCE_READ_CHUNK * stride))
        state.block = block
    end

    state.buffer:Seek(index % REFERENCE_READ_CHUNK * stride * 8)

    return state.buffer
end

--- Loads one raw lump through NikNaks without allocating every face's metadata.
function EDITOR:GetReferenceLump(reference, lumpID, stride, maximum)
    local raw = reference.bsp:GetLumpString(lumpID)
    if ( !isstring(raw) or #raw % stride != 0 or #raw / stride > maximum ) then
        error("Unsupported NikNaks outline lump " .. tostring(lumpID))
    end

    return raw, #raw / stride
end

--- Adds a deduplicated brush edge to three bounded spatial indexes.
---@param first Vector
---@param last Vector
function EDITOR:AddReferenceEdge(first, last)
    local reference = self.reference

    if ( first.x == last.x and first.y == last.y and first.z == last.z ) then
        return
    end

    local firstKey = string.format("%.2f,%.2f,%.2f", first.x, first.y, first.z)
    local lastKey = string.format("%.2f,%.2f,%.2f", last.x, last.y, last.z)
    local key = firstKey < lastKey and firstKey .. ":" .. lastKey or lastKey .. ":" .. firstKey
    if ( reference.seen[key] ) then
        return
    end

    reference.seen[key] = true
    local edge = { first = first, last = last, index = #reference.edges + 1 }
    reference.edges[#reference.edges + 1] = edge

    for kind, basis in pairs(BASES) do
        local firstU, lastU = first[basis.u], last[basis.u]
        local firstV, lastV = first[basis.v], last[basis.v]
        local lowU = math.floor(math.min(firstU, lastU) / REFERENCE_CELL)
        local highU = math.floor(math.max(firstU, lastU) / REFERENCE_CELL)
        local lowV = math.floor(math.min(firstV, lastV) / REFERENCE_CELL)
        local highV = math.floor(math.max(firstV, lastV) / REFERENCE_CELL)
        if ( (highU - lowU + 1) * (highV - lowV + 1) > REFERENCE_CELL_LIMIT ) then
            reference.large[kind][#reference.large[kind] + 1] = edge
            continue
        end

        for u = lowU, highU do
            local column = reference.indexes[kind][u]
            if ( !column ) then
                column = {}
                reference.indexes[kind][u] = column
            end

            for v = lowV, highV do
                local cell = column[v] or {}
                column[v] = cell
                cell[#cell + 1] = edge
            end
        end
    end
end

--- Advances one NikNaks loading stage or a bounded batch of world-face edges.
function EDITOR:AdvanceReference(reference)
    if ( reference.stage == "map" ) then
        local bsp, reason = NikNaks.Map()
        if ( !bsp or !isfunction(bsp.GetLumpString) or !isfunction(bsp.GetBModels) ) then
            error("NikNaks could not open this BSP: " .. tostring(reason))
        end

        reference.bsp = bsp
        reference.stage = "models"
        return
    elseif ( reference.stage == "models" ) then
        local world = reference.bsp:GetBModels()[0]
        if ( !world or !isnumber(world.firstface) or !isnumber(world.numfaces) or world.firstface < 0 or world.numfaces < 0 ) then
            error("NikNaks returned no world brush model")
        end

        reference.firstFace = world.firstface
        reference.lastFace = world.firstface + world.numfaces
        reference.face = world.firstface
        reference.stage = "vertex_data"
        return
    elseif ( reference.stage == "vertex_data" ) then
        reference.vertexRaw, reference.vertexCount = self:GetReferenceLump(reference, 3, BSP_VERTEX_BYTES, 65536)
        reference.vertex = 0
        reference.stage = "vertices"
        return
    elseif ( reference.stage == "edge_data" ) then
        reference.edgeRaw, reference.edgeCount = self:GetReferenceLump(reference, 12, BSP_EDGE_BYTES, 256000)
        reference.stage = "surf_data"
        return
    elseif ( reference.stage == "surf_data" ) then
        reference.surfRaw, reference.surfCount = self:GetReferenceLump(reference, 13, BSP_SURFEDGE_BYTES, 512000)
        reference.stage = "face_data"
        return
    elseif ( reference.stage == "face_data" ) then
        local faceCount
        reference.faceRaw, faceCount = self:GetReferenceLump(reference, 7, BSP_FACE_BYTES, 65536)
        if ( reference.lastFace > faceCount ) then
            error("NikNaks world-face range exceeds the face lump")
        end

        reference.stage = "faces"
        return
    end

    local deadline = SysTime() + REFERENCE_BUILD_BUDGET
    local processed = 0
    while ( SysTime() < deadline and processed < REFERENCE_BATCH_LIMIT and #reference.edges < REFERENCE_LIMIT ) do
        processed = processed + 1

        if ( reference.stage == "vertices" ) then
            if ( reference.vertex >= reference.vertexCount ) then
                reference.vertexRaw = nil
                reference.buffers.vertices = nil
                reference.stage = "edge_data"
                return
            end

            local buffer = self:GetReferenceBuffer(reference, "vertices", reference.vertexRaw, reference.vertex, BSP_VERTEX_BYTES)
            reference.vertexPool[reference.vertex] = buffer:ReadVector()
            reference.vertex = reference.vertex + 1
            continue
        end

        if ( (reference.remaining or 0) <= 0 ) then
            if ( reference.face >= reference.lastFace ) then
                self:FinishReference()
                return
            end

            local buffer = self:GetReferenceBuffer(reference, "faces", reference.faceRaw, reference.face, BSP_FACE_BYTES)
            buffer:Skip(32)
            reference.surf = buffer:ReadLong()
            reference.remaining = buffer:ReadShort()
            reference.face = reference.face + 1

            if ( reference.surf < 0 or reference.remaining < 0 or reference.surf + reference.remaining > reference.surfCount ) then
                error("NikNaks returned an invalid face edge range")
            end

            continue
        end

        local surf = self:GetReferenceBuffer(reference, "surf", reference.surfRaw, reference.surf, BSP_SURFEDGE_BYTES):ReadLong()
        reference.surf = reference.surf + 1
        reference.remaining = reference.remaining - 1
        local edgeIndex = math.abs(surf)
        if ( edgeIndex >= reference.edgeCount ) then
            error("NikNaks returned an invalid edge index")
        end

        if ( reference.seenSource[edgeIndex] ) then
            continue
        end

        reference.seenSource[edgeIndex] = true
        local buffer = self:GetReferenceBuffer(reference, "edges", reference.edgeRaw, edgeIndex, BSP_EDGE_BYTES)
        local first, last = reference.vertexPool[buffer:ReadUShort()], reference.vertexPool[buffer:ReadUShort()]
        if ( !isvector(first) or !isvector(last) ) then
            error("NikNaks returned an invalid edge vertex")
        end

        self:AddReferenceEdge(first, last)
    end

    if ( #reference.edges >= REFERENCE_LIMIT ) then
        reference.bLimited = true
        self:FinishReference()
    end
end

--- Extracts outlines outside Paint and preserves a clear error when NikNaks cannot read the map.
function EDITOR:BuildReference()
    local reference = self.reference
    if ( !reference or reference.bReady ) then
        return
    end

    local bSuccess, reason = pcall(self.AdvanceReference, self, reference)
    if ( !bSuccess ) then
        self:FinishReference("@builder.panel.reference.unavailable")
        marauth.util:PrintWarning("[Build Editor] " .. tostring(reason))
    end
end

local PANEL = {}

function PANEL:Init()
    self.kind = "perspective"
    self.pan = vector_origin
    self.activeFraction = 0
    self:SetMouseInputEnabled(true)
    self:SetKeyboardInputEnabled(true)
    self:SetCursor("crosshair")
end

--- Schedules the view to fade up from black when the workspace opens.
---@param delay number Seconds to wait first, which staggers the four panes.
function PANEL:BeginReveal(delay)
    if ( ui.HasMotion() ) then
        self.revealAt = RealTime() + delay
    end
end

--- Configures a perspective or axis-aligned orthographic viewport.
---@param kind string
function PANEL:SetEditorView(kind)
    if ( kind != "perspective" and !BASES[kind] ) then
        return
    end

    if ( self.gesture ) then
        EDITOR:CancelDraft()
    end

    self.gesture, self.navigation, self.rectangle = nil, nil, nil
    self.bCameraNavigation = false
    self.bMagnify = false
    self.zoneDrag, self.shapeDrag = nil, nil
    self:MouseCapture(false)
    self.kind = kind
    self.pan = vector_origin

    if ( kind == "perspective" ) then
        EDITOR.perspectiveViewport = self
    elseif ( EDITOR.perspectiveViewport == self ) then
        EDITOR.perspectiveViewport = nil
    end
end

--- Enables Hammer's persistent perspective navigation without moving the player.
---@param bEnabled boolean
function PANEL:SetCameraNavigation(bEnabled)
    self.bCameraNavigation = bEnabled == true and self.kind == "perspective"
    self.navigation = nil
    self.lastCursorX, self.lastCursorY = self:CursorPos()
    EDITOR.activeViewport = self
    self:RequestFocus()
end

--- Chooses click-to-zoom in an orthographic viewport.
---@param bEnabled boolean
function PANEL:SetMagnifyMode(bEnabled)
    self.bMagnify = bEnabled == true and self.kind != "perspective"
    EDITOR.activeViewport = self
    self:RequestFocus()
end

--- Returns the viewport's world-space camera basis.
function PANEL:GetBasis()
    if ( self.kind == "perspective" ) then
        local angles = EDITOR.camera and EDITOR.camera.ang or angle_zero
        return angles:Right(), angles:Up(), angles:Forward()
    end

    local basis = BASES[self.kind]

    return basis.right, basis.up, basis.forward
end

--- Returns the shared focus plus this orthographic viewport's independent pan.
function PANEL:GetCenter()
    return (EDITOR.focus or vector_origin) + self.pan
end

--- Returns this view's scale in world units per pixel.
---@return number
function PANEL:GetZoom()
    return self.zoom or EDITOR.zoom or 2
end

--- Changes one 2D view's magnification, synchronizing other views while Ctrl is held.
---@param zoom number
function PANEL:SetZoom(zoom)
    self.zoomGoal = math.Clamp(zoom, 0.125, 256)
    self.flight = nil

    if ( input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL) ) then
        for _, viewport in pairs(EDITOR.viewports or {}) do
            if ( viewport.kind != "perspective" ) then
                viewport.zoomGoal = self.zoomGoal
                viewport.flight = nil
            end
        end
    end
end

--- Eases the magnification toward its goal, holding the world point under the zoom anchor still.
function PANEL:StepZoom()
    local goal = self.zoomGoal

    if ( !goal or self.kind == "perspective" ) then
        return
    end

    local zoom = math.exp(ui.Damp(math.log(self:GetZoom()), math.log(goal), 20))

    if ( math.abs(zoom / goal - 1) < 0.002 ) then
        zoom = goal
        self.zoomGoal = nil
    end

    local anchorX, anchorY = self.zoomAnchorX, self.zoomAnchorY

    if ( !anchorX ) then
        self.zoom = zoom
        return
    end

    local before = self:GetRay(anchorX, anchorY)
    self.zoom = zoom
    self.pan = self.pan + before - self:GetRay(anchorX, anchorY)
end

--- Advances a framing move started by `EDITOR:FlyViewsTo`.
function PANEL:StepFlight()
    local flight = self.flight

    if ( !flight ) then
        return
    end

    local fraction = ui.Ease(ui.Progress(flight.startedAt, FLIGHT_TIME))
    self.pan = flight.pan * (1 - fraction)
    self.zoom = math.exp(Lerp(fraction, math.log(flight.zoom), math.log(EDITOR.zoom)))

    if ( fraction >= 1 ) then
        self.flight = nil
        self.pan = vector_origin
        self.zoom = nil
    end
end

--- Tracks what is under the cursor for the hover highlight and the status bar's coordinates.
function PANEL:UpdateHover()
    if ( self.kind == "perspective" or !self:IsHovered() ) then
        self.hoverRecord = nil
        return
    end

    local x, y = self:CursorPos()
    local basis = BASES[self.kind]
    local origin = self:GetRay(x, y)
    local cursor = EDITOR.cursorWorld or {}
    cursor.u = EDITOR:SnapNumber(origin[basis.u])
    cursor.v = EDITOR:SnapNumber(origin[basis.v])
    cursor.view = self
    EDITOR.cursorWorld = cursor

    if ( RealTime() < (self.nextHover or 0) or self.gesture or self.navigation or self.rectangle ) then
        return
    end

    self.nextHover = RealTime() + HOVER_INTERVAL
    local hit = self:Pick(x, y)[1]
    self.hoverRecord = hit and hit.record or nil
    local grip = EDITOR.tool == "zone" and self:PickShapeGrip(x, y)
    local cursor = "crosshair"

    if ( grip ) then
        cursor = grip.bMove and "sizeall" or (grip.u == 0 and "sizens" or (grip.v == 0 and "sizewe" or (grip.u == grip.v and "sizenesw" or "sizenwse")))
    end

    if ( self.cursorName != cursor ) then
        self.cursorName = cursor
        self:SetCursor(cursor)
    end
end

--- Calibrates projection against the engine's custom-view aim vectors.
function PANEL:GetProjectionScale()
    local width, height = self:GetSize()
    local fov = EDITOR:GetCameraFOV()
    local key = width .. ":" .. height .. ":" .. fov
    if ( self.scaleKey != key ) then
        self.scaleKey = key
        local angles = angle_zero
        local horizontal = util.AimVector(angles, fov, width, height * 0.5, width, height)
        local vertical = util.AimVector(angles, fov, width * 0.5, 0, width, height)
        self.scaleX = width * 0.5 * horizontal:Dot(angles:Forward()) / math.max(math.abs(horizontal:Dot(angles:Right())), 0.000001)
        self.scaleY = height * 0.5 * vertical:Dot(angles:Forward()) / math.max(math.abs(vertical:Dot(angles:Up())), 0.000001)
    end

    return self.scaleX, self.scaleY
end

--- Projects a world point into viewport-local pixels without global camera state.
---@param point Vector
---@return table|nil
function PANEL:Project(point)
    local width, height = self:GetSize()
    local right, up, forward = self:GetBasis()
    if ( self.kind != "perspective" ) then
        local delta = point - self:GetCenter()
        local zoom = self:GetZoom()
        return { x = width * 0.5 + delta:Dot(right) / zoom, y = height * 0.5 - delta:Dot(up) / zoom }
    end

    local delta = point - EDITOR.camera.pos
    local depth = delta:Dot(forward)
    if ( depth <= 1 ) then
        return
    end

    local scaleX, scaleY = self:GetProjectionScale()

    return { x = width * 0.5 + delta:Dot(right) * scaleX / depth, y = height * 0.5 - delta:Dot(up) * scaleY / depth, depth = depth }
end

--- Returns the world ray beneath viewport-local cursor coordinates.
function PANEL:GetRay(x, y)
    local width, height = self:GetSize()
    if ( self.kind == "perspective" ) then
        return EDITOR.camera.pos, util.AimVector(EDITOR.camera.ang, EDITOR:GetCameraFOV(), x, y, width, height)
    end

    local right, up, forward = self:GetBasis()
    local zoom = self:GetZoom()
    local point = self:GetCenter() + right * (x - width * 0.5) * zoom - up * (y - height * 0.5) * zoom

    return point - forward * PICK_DISTANCE, forward
end

--- Picks a placement transform from an extension hook, map geometry, or the active orthographic plane.
---@return Vector position
---@return Angle|nil angles
---@return boolean bAttached
function PANEL:GetPlacementPoint(x, y)
    local origin, direction = self:GetRay(x, y)
    local position, angles, bAttached = hook.Run("MarauthBuilderGetPlacementPoint", self, origin, direction, EDITOR.draft)
    if ( isvector(position) ) then
        return position, angles, bAttached == true
    end

    if ( self.kind != "perspective" ) then
        return origin + direction * PICK_DISTANCE
    end

    local trace = util.TraceLine({ start = origin, endpos = origin + direction * PICK_DISTANCE, mask = MASK_SOLID, filter = EDITOR.IsSurfaceEntity })
    if ( trace.Hit ) then
        return trace.HitPos, nil, false, trace.HitNormal
    end

    return EDITOR:RayPlane(origin, direction, EDITOR.focus, EDITOR.camera.ang:Forward()) or origin + direction * 256
end

--- Tests strict physical containment between authored boxes and spheres.
function EDITOR:ZoneContainsZone(container, child)
    if ( container == child or container.collection != "zones" or child.collection != "zones" ) then
        return false
    end

    if ( (container.type != "box" and container.type != "sphere") or (child.type != "box" and child.type != "sphere") ) then
        return false
    end

    if ( container.type == "sphere" ) then
        local center = container.center or container.pos
        local radius = tonumber(container.radius) or 0

        if ( child.type == "sphere" ) then
            local childRadius = tonumber(child.radius) or 0
            return radius > childRadius + 0.001 and center:Distance(child.center or child.pos) + childRadius <= radius + 0.001
        end

        local x = math.max(math.abs(child.mins.x - center.x), math.abs(child.maxs.x - center.x))
        local y = math.max(math.abs(child.mins.y - center.y), math.abs(child.maxs.y - center.y))
        local z = math.max(math.abs(child.mins.z - center.z), math.abs(child.maxs.z - center.z))
        return x * x + y * y + z * z <= radius * radius
    end

    local mins, maxs = child.mins, child.maxs

    if ( child.type == "sphere" ) then
        local center = child.center or child.pos
        local radius = tonumber(child.radius) or 0
        local extent = Vector(radius, radius, radius)
        mins, maxs = center - extent, center + extent
    end

    local bStrict = false

    for _, axis in ipairs({ "x", "y", "z" }) do
        if ( mins[axis] < container.mins[axis] - 0.001 or maxs[axis] > container.maxs[axis] + 0.001 ) then
            return false
        end

        if ( mins[axis] > container.mins[axis] + 0.001 or maxs[axis] < container.maxs[axis] - 0.001 ) then
            bStrict = true
        end
    end

    return bStrict
end

--- Orders nested zone hits before their containers while preserving unrelated depth order.
function EDITOR:OrderPickHits(hits)
    local after, blocked = {}, {}
    local bNested = false

    for index = 1, #hits do
        after[index], blocked[index] = {}, 0
    end

    for childIndex, child in ipairs(hits) do
        for containerIndex, container in ipairs(hits) do
            if ( self:ZoneContainsZone(container.record, child.record) ) then
                after[childIndex][#after[childIndex] + 1] = containerIndex
                blocked[containerIndex] = blocked[containerIndex] + 1
                bNested = true
            end
        end
    end

    if ( !bNested ) then
        return hits
    end

    local ordered, used = {}, {}

    for _ = 1, #hits do
        local nextIndex

        for index = 1, #hits do
            if ( !used[index] and blocked[index] == 0 ) then
                nextIndex = index
                break
            end
        end

        if ( !nextIndex ) then
            return hits
        end

        used[nextIndex] = true
        ordered[#ordered + 1] = hits[nextIndex]

        for _, index in ipairs(after[nextIndex]) do
            blocked[index] = blocked[index] - 1
        end
    end

    return ordered
end

--- Returns all authored ray hits, ordered deterministically for repeated-click cycling.
function PANEL:Pick(x, y)
    local origin, direction = self:GetRay(x, y)
    local hits = {}
    local cutoff = 1
    if ( self.kind == "perspective" ) then
        local trace = util.TraceLine({ start = origin, endpos = origin + direction * PICK_DISTANCE, mask = MASK_SOLID_BRUSHONLY, filter = LocalPlayer() })
        cutoff = trace.Fraction or 1
    end

    for _, record in ipairs(EDITOR:GetVisibleRecords()) do
        local mins, maxs = EDITOR:GetBounds(record)
        local hit, normal, fraction = util.IntersectRayWithOBB(origin, direction * PICK_DISTANCE * (self.kind == "perspective" and 1 or 2), record.pos, record.ang or angle_zero, mins, maxs)
        if ( hit and (self.kind != "perspective" or fraction <= cutoff + 0.0001) ) then
            hits[#hits + 1] = { record = record, distance = fraction, normal = normal }
        end
    end

    table.sort(hits, function(first, last)
        if ( first.distance == last.distance ) then
            return EDITOR:Key(first.record.collection, first.record.id) < EDITOR:Key(last.record.collection, last.record.id)
        end

        return first.distance < last.distance
    end)

    return EDITOR:OrderPickHits(hits)
end

--- Returns a projected rectangle enclosing an authored object.
function PANEL:GetRecordRect(record)
    if ( self.kind != "perspective" ) then
        local projection = self:GetOrthoProjection()
        local mins, maxs = EDITOR:GetWorldBounds(record)
        return projection.offsetX + mins[projection.u] * projection.scale, projection.offsetY - maxs[projection.v] * projection.scale,
            projection.offsetX + maxs[projection.u] * projection.scale, projection.offsetY - mins[projection.v] * projection.scale
    end

    local lowX, lowY = math.huge, math.huge
    local highX, highY = -math.huge, -math.huge
    for _, point in ipairs(EDITOR:GetCorners(record)) do
        local screen = self:Project(point)
        if ( screen ) then
            lowX, lowY = math.min(lowX, screen.x), math.min(lowY, screen.y)
            highX, highY = math.max(highX, screen.x), math.max(highY, screen.y)
        end
    end

    if ( lowX == math.huge ) then
        return
    end

    return lowX, lowY, highX, highY
end

--- Reuses scalar orthographic projection values without temporary vectors or point tables.
function PANEL:GetOrthoProjection(w, h)
    if ( !w ) then
        w, h = self:GetSize()
    end

    local basis = BASES[self.kind]
    local focus = EDITOR.focus or vector_origin
    local pan = self.pan or vector_origin
    local projection = self.orthoProjection or {}
    self.orthoProjection = projection
    projection.u, projection.v = basis.u, basis.v
    projection.scale = 1 / self:GetZoom()
    projection.offsetX = w * 0.5 - (focus[basis.u] + pan[basis.u]) * projection.scale
    projection.offsetY = h * 0.5 + (focus[basis.v] + pan[basis.v]) * projection.scale

    return projection
end

--- Reuses rotation geometry while its scalar world pivot and radius remain unchanged.
function PANEL:GetRotationHandles(pivot, radius)
    local cache = self.rotationHandles

    if ( cache and cache.x == pivot.x and cache.y == pivot.y and cache.z == pivot.z and cache.radius == radius ) then
        return cache.handles
    end

    local center = Vector(pivot.x, pivot.y, pivot.z)
    local handles = {}

    for _, axis in ipairs(AXES) do
        local ring = ROTATION_RINGS[axis]
        local points = {}

        for index = 1, #ring.offsets, 3 do
            points[#points + 1] = Vector(center.x + ring.offsets[index] * radius, center.y + ring.offsets[index + 1] * radius, center.z + ring.offsets[index + 2] * radius)
        end

        handles[#handles + 1] = { kind = "rotate", axis = axis, pivot = center, tangent = ring.tangent, bitangent = ring.bitangent, points = points }
    end

    self.rotationHandles = { x = pivot.x, y = pivot.y, z = pivot.z, radius = radius, handles = handles }

    return handles
end

--- Creates constant-pixel manipulation handles around the authored selection pivot.
function PANEL:GetHandles()
    if ( EDITOR.tool == "select" or EDITOR.tool == "zone" or EDITOR.draft and EDITOR.draft.bPlacement ) then
        return {}
    end

    local records = EDITOR.draft and EDITOR.draft.records or {}
    if ( !EDITOR.draft ) then
        for _, target in ipairs(EDITOR:GetTargets()) do
            records[#records + 1] = EDITOR:GetRecord(target.collection, target.id)
        end
    end

    if ( #records == 0 ) then
        return {}
    end

    local draft = EDITOR.draft
    local pivot = draft and (draft.action == "transform" or draft.action == "duplicate") and draft.previewPos

    if ( !isvector(pivot) ) then
        pivot = vector_origin

        for _, record in ipairs(records) do
            pivot = pivot + record.pos
        end

        pivot = pivot / #records
    end

    local screen = self:Project(pivot)
    if ( !screen ) then
        return {}
    end

    local units = self:GetZoom()
    if ( self.kind == "perspective" ) then
        units = screen.depth / self:GetProjectionScale()
    end

    local radius = units * 56
    local handles = {}
    if ( EDITOR.tool == "resize" and #records == 1 ) then
        local record = records[1]
        if ( record.collection == "zones" and record.type == "box" ) then
            for _, point in ipairs(EDITOR:GetCorners(record)) do
                handles[#handles + 1] = { kind = "corner", pos = point, pivot = pivot }
            end

            for _, axis in ipairs(AXES) do
                for _, sign in ipairs({ -1, 1 }) do
                    local point = Vector(pivot.x, pivot.y, pivot.z)
                    point[axis] = sign < 0 and record.mins[axis] or record.maxs[axis]
                    handles[#handles + 1] = { kind = "face", pos = point, pivot = pivot, axis = axis, sign = sign }
                end
            end
        elseif ( record.collection == "zones" ) then
            local right = self:GetBasis()
            handles[#handles + 1] = { kind = "radius", pos = pivot + right * math.max(record.radius or 0, 8), pivot = pivot }
        elseif ( marauth.builder:GetBoxResizer(record) ) then
            local mins, maxs = EDITOR:GetBounds(record)
            local center = (mins + maxs) * 0.5
            local angles = record.ang or angle_zero
            for _, axis in ipairs(AXES) do
                local direction = LocalToWorld(DIRECTIONS[axis], angle_zero, vector_origin, angles)
                for _, sign in ipairs({ -1, 1 }) do
                    local point = Vector(center)
                    point[axis] = sign < 0 and mins[axis] or maxs[axis]
                    handles[#handles + 1] = { kind = "local_face", pos = LocalToWorld(point, angle_zero, record.pos, angles), pivot = pivot, axis = axis, sign = sign, direction = direction }
                end
            end
        else
            local corners = EDITOR:GetCorners(record)
            handles[#handles + 1] = { kind = "scale", pos = corners[#corners], pivot = pivot }
        end

        return handles
    end

    if ( EDITOR.tool == "rotate" ) then
        return EDITOR:GetSupportedTools().rotate and self:GetRotationHandles(pivot, radius) or handles
    end

    for _, axis in ipairs(AXES) do
        local direction = DIRECTIONS[axis]
        handles[#handles + 1] = { kind = "axis", axis = axis, pos = pivot + direction * radius, pivot = pivot }
    end

    if ( EDITOR.tool == "move" ) then
        for _, normalAxis in ipairs(AXES) do
            local axes = {}
            for _, axis in ipairs(AXES) do
                if ( axis != normalAxis ) then
                    axes[#axes + 1] = DIRECTIONS[axis]
                end
            end

            handles[#handles + 1] = { kind = "plane", normal = DIRECTIONS[normalAxis], pos = pivot + (axes[1] + axes[2]) * radius * 0.28, pivot = pivot }
        end
    end

    return handles
end

--- Finds the nearest visible manipulation handle under the cursor.
function PANEL:PickHandle(x, y)
    local best
    local bestDistance = 64
    for _, handle in ipairs(self:GetHandles()) do
        if ( handle.points ) then
            for index = 2, #handle.points do
                local first = self:Project(handle.points[index - 1])
                local last = self:Project(handle.points[index])
                if ( first and last ) then
                    local distance = EDITOR:SegmentDistance(x, y, first, last)
                    if ( distance < bestDistance ) then
                        best, bestDistance = handle, distance
                    end
                end
            end
        else
            local screen = self:Project(handle.pos)
            local pivot = self:Project(handle.pivot)
            if ( screen and pivot and (handle.kind != "axis" or (screen.x - pivot.x) ^ 2 + (screen.y - pivot.y) ^ 2 > 25) ) then
                local distance = handle.kind == "axis" and EDITOR:SegmentDistance(x, y, pivot, screen) or (screen.x - x) ^ 2 + (screen.y - y) ^ 2
                if ( distance < bestDistance ) then
                    best, bestDistance = handle, distance
                end
            end
        end
    end

    return best
end

--- Returns whether the key that turns a drag into a copy is held.
---@return boolean
function PANEL:IsCopyHeld()
    return input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
end

--- Finds the selected object among overlapping hits while Shift is held, so a Shift+drag copies the selection rather than cycling on to whatever sits on top of it.
---@param hits table
---@return number|nil
function PANEL:GetSelectedHit(hits)
    if ( !self:IsCopyHeld() ) then
        return
    end

    for index, hit in ipairs(hits) do
        if ( EDITOR.selection and EDITOR.selection[EDITOR:Key(hit.record.collection, hit.record.id)] ) then
            return index
        end
    end
end

--- Captures the original geometry and one drag plane for a manipulation gesture. Move and rotate drags can become a copy, which Shift does at any point before the mouse is let go.
function PANEL:BeginHandle(handle, x, y)
    local tool = EDITOR.tool == "select" and "move" or EDITOR.tool
    if ( !EDITOR:GetSupportedTools()[tool] ) then
        return
    end

    local bTransform = tool == "move" or tool == "rotate"
    local bCopyable = bTransform and EDITOR:GetSupportedOperations().duplicate != false
    local bClone = bTransform and self:IsCopyHeld()
    if ( bClone and !bCopyable ) then
        if ( EDITOR.SetStatus ) then
            EDITOR:SetStatus(marauth.language:Get("builder.panel.status.duplicate_together"), false)
        end

        return
    end

    local draft = EDITOR:BeginDraft(bClone and "duplicate" or tool == "resize" and "update" or "transform")
    if ( !draft ) then
        return
    end

    local origin, direction = self:GetRay(x, y)
    local _, _, forward = self:GetBasis()
    local normal = handle.normal or forward
    if ( handle.axis ) then
        local axis = handle.direction or DIRECTIONS[handle.axis]
        normal = handle.kind == "rotate" and axis or (forward - axis * forward:Dot(axis)):GetNormalized()
    end

    local start = EDITOR:RayPlane(origin, direction, handle.pos or handle.pivot, normal)
    if ( !start ) then
        EDITOR:CancelDraft()
        return
    end

    self.gesture = { handle = handle, tool = tool, normal = normal, start = start, plane = handle.pos or handle.pivot, x = x, y = y, bCopyable = bCopyable }
    self:MouseCapture(true)
end

--- Updates a captured draft without touching live entities or networking. Shift turns a drag into a copy for good, because letting go of it a moment before the mouse must not move the original.
function PANEL:UpdateGesture(x, y)
    local gesture = self.gesture
    local draft = EDITOR.draft
    if ( !gesture or !draft ) then
        return
    end

    if ( gesture.bCopyable and draft.action == "transform" and self:IsCopyHeld() ) then
        draft.action = "duplicate"
        EDITOR:IndexDraftRecords()
    end

    if ( !gesture.bStarted and math.abs(x - gesture.x) + math.abs(y - gesture.y) < 2 ) then
        return
    end

    local bSnap = EDITOR.bSnap != false and !input.IsKeyDown(KEY_LALT) and !input.IsKeyDown(KEY_RALT)
    if ( gesture.lastX == x and gesture.lastY == y and gesture.bLastSnap == bSnap and gesture.lastGrid == EDITOR.grid ) then
        return
    end

    local handle = gesture.handle
    local origin, direction = self:GetRay(x, y)
    local point = EDITOR:RayPlane(origin, direction, gesture.plane, gesture.normal)
    if ( !point ) then
        return
    end

    gesture.bStarted = true
    gesture.lastX, gesture.lastY = x, y
    gesture.bLastSnap, gesture.lastGrid = bSnap, EDITOR.grid
    local delta = point - gesture.start
    if ( gesture.tool == "move" ) then
        if ( handle.axis ) then
            local axis = DIRECTIONS[handle.axis]
            delta = axis * delta:Dot(axis)
        end

        local position = delta:LengthSqr() < 0.000001 and draft.pivot or EDITOR:SnapVector(draft.pivot + delta)
        if ( handle.axis ) then
            for _, axis in ipairs(AXES) do
                if ( axis != handle.axis ) then
                    position[axis] = draft.pivot[axis]
                end
            end
        elseif ( handle.normal ) then
            position = position - handle.normal * (position - draft.pivot):Dot(handle.normal)
        elseif ( self.kind != "perspective" ) then
            local _, _, forward = self:GetBasis()
            position = position - forward * (position - draft.pivot):Dot(forward)
        end

        EDITOR:PreviewTransform(position, draft.pivotAng)
    elseif ( gesture.tool == "rotate" ) then
        local first = gesture.start - draft.pivot
        local last = point - draft.pivot
        local initial = math.atan2(first:Dot(handle.bitangent), first:Dot(handle.tangent))
        local current = math.atan2(last:Dot(handle.bitangent), last:Dot(handle.tangent))
        local degrees = math.deg(current - initial)
        if ( EDITOR.bSnap != false and !input.IsKeyDown(KEY_LALT) and !input.IsKeyDown(KEY_RALT) ) then
            degrees = math.Round(degrees / 15) * 15
        end

        local angles = Angle(handle.axis == "y" and -degrees or 0, handle.axis == "z" and degrees or 0, handle.axis == "x" and degrees or 0)
        EDITOR:PreviewTransform(draft.pivot, angles)
    else
        self:UpdateResize(handle, point, delta)
    end
end

--- Previews box faces, box corners, radial zones, the faces of an object's authored box, or uniform model scale.
function PANEL:UpdateResize(handle, point, delta)
    local draft = EDITOR.draft
    local original = draft.originals[1]
    local record = EDITOR:CopyAuthoredValue(original)
    local bBoxChanged = false
    EDITOR:InvalidateBounds(record)

    if ( handle.kind == "local_face" ) then
        local originalMins, originalMaxs = EDITOR:GetBounds(original)
        local mins, maxs = Vector(originalMins), Vector(originalMaxs)
        local corner = handle.sign < 0 and mins or maxs
        corner[handle.axis] = EDITOR:SnapNumber(corner[handle.axis] + delta:Dot(handle.direction))

        if ( handle.sign < 0 ) then
            corner[handle.axis] = math.min(corner[handle.axis], maxs[handle.axis] - 1)
        else
            corner[handle.axis] = math.max(corner[handle.axis], mins[handle.axis] + 1)
        end

        draft.values = marauth.builder:GetBoxResizer(record)(record, mins, maxs)
        bBoxChanged = !marauth.builder:ValuesEqual(originalMins, mins) or !marauth.builder:ValuesEqual(originalMaxs, maxs)
    elseif ( handle.kind == "face" ) then
        local corner = handle.sign < 0 and record.mins or record.maxs
        if ( math.abs(delta[handle.axis]) > 0.000001 ) then
            corner[handle.axis] = EDITOR:SnapNumber(corner[handle.axis] + delta[handle.axis])
        end

        if ( handle.sign < 0 ) then
            corner[handle.axis] = math.min(corner[handle.axis], record.maxs[handle.axis] - 1)
        else
            corner[handle.axis] = math.max(corner[handle.axis], record.mins[handle.axis] + 1)
        end

        draft.values = { mins = record.mins, maxs = record.maxs }
    elseif ( handle.kind == "corner" ) then
        local nextPoint = delta:LengthSqr() > 0.000000000001 and EDITOR:SnapVector(handle.pos + delta) or handle.pos
        if ( self.kind != "perspective" ) then
            local _, _, forward = self:GetBasis()
            nextPoint = nextPoint - forward * (nextPoint - handle.pos):Dot(forward)
        end

        for _, axis in ipairs(AXES) do
            if ( math.abs(handle.pos[axis] - original.mins[axis]) < 0.01 ) then
                record.mins[axis] = math.min(nextPoint[axis], record.maxs[axis] - 1)
            else
                record.maxs[axis] = math.max(nextPoint[axis], record.mins[axis] + 1)
            end
        end

        draft.values = { mins = record.mins, maxs = record.maxs }
    elseif ( handle.kind == "radius" ) then
        local radial = (handle.pos - original.pos):GetNormalized()
        local distance = delta:Dot(radial)
        if ( math.abs(distance) > 0.000001 ) then
            record.radius = math.Clamp(EDITOR:SnapNumber((original.radius or 0) + distance), record.type == "sphere" and 1 or 0, 32768)
        end

        draft.values = { radius = record.radius }
    elseif ( handle.kind == "scale" ) then
        local initial = handle.pos:Distance(original.pos)
        local scale = tonumber(original.appearance and original.appearance.scale) or 1
        local ratio = math.Clamp((handle.pos + delta):Distance(original.pos) / math.max(initial, 1), 0.05 / scale, 16 / scale)
        record.appearance = table.Copy(original.appearance or {})
        record.appearance.scale = scale * ratio
        local mins, maxs = EDITOR:GetBounds(original)
        record.boundsMins = mins * ratio
        record.boundsMaxs = maxs * ratio
        draft.values = { modelScale = record.appearance.scale }
    end

    if ( record.collection == "zones" ) then
        EDITOR:UpdateZoneBounds(record)
    end

    draft.records[1] = record
    EDITOR:IndexDraftRecords()
    draft.bChanged = bBoxChanged or !marauth.builder:ValuesEqual(original.mins, record.mins) or !marauth.builder:ValuesEqual(original.maxs, record.maxs) or original.radius != record.radius or (original.appearance and original.appearance.scale or 1) != (record.appearance and record.appearance.scale or 1)
    EDITOR:UpdateGhosts()
end

function PANEL:OnMousePressed(button)
    if ( !EDITOR:IsActive() ) then
        return
    end

    EDITOR.activeViewport = self
    self:RequestFocus()
    local x, y = self:CursorPos()
    local bSpace = input.IsKeyDown(KEY_SPACE)
    local bShift = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)

    if ( self.bMagnify and (button == MOUSE_LEFT or button == MOUSE_RIGHT) ) then
        self:OnMouseWheeled(button == MOUSE_LEFT and 1 or -1)
        return
    end

    local bCombined = self.kind == "perspective" and ((button == MOUSE_LEFT and input.IsMouseDown(MOUSE_RIGHT)) or (button == MOUSE_RIGHT and input.IsMouseDown(MOUSE_LEFT)))
    if ( button == MOUSE_RIGHT or button == MOUSE_MIDDLE or (button == MOUSE_LEFT and (bSpace or self.bCameraNavigation)) ) then
        if ( self.gesture ) then
            EDITOR:CancelDraft()
            self.gesture = nil
        end

        local mode = self.kind == "perspective" and "look" or "pan"
        if ( self.kind == "perspective" and (bCombined or (bSpace and button == MOUSE_RIGHT)) ) then
            mode = (bCombined or bShift) and "travel" or "plane"
        end

        self.flight = nil
        self.zoomGoal = nil
        EDITOR.cameraFlight = nil
        self.navigation = { button = button, mode = mode, x = x, y = y, startX = x, startY = y, bPlainRight = button == MOUSE_RIGHT and !bSpace and !bCombined }
        self:MouseCapture(true)
        return
    end

    if ( button != MOUSE_LEFT ) then
        return
    end

    if ( EDITOR.worldPick ) then
        local origin, direction = self:GetRay(x, y)
        EDITOR:CompleteWorldPick(util.TraceLine({ start = origin, endpos = origin + direction * PICK_DISTANCE, mask = MASK_SOLID, filter = LocalPlayer() }))
        return
    end

    if ( EDITOR.tool == "zone" ) then
        self:BeginZoneGesture(x, y)
        return
    end

    if ( EDITOR.draft and EDITOR.draft.bBoundsPreview ) then
        return
    end

    if ( EDITOR.draft and EDITOR.draft.bPlacement ) then
        local position, angles, bAttached, normal = self:GetPlacementPoint(x, y)
        EDITOR:UpdatePlacement(position, angles, bAttached, normal)
        EDITOR:CommitDraft()
        return
    end

    local handle = self:PickHandle(x, y)
    if ( handle ) then
        self:BeginHandle(handle, x, y)
        return
    end

    local bAdd = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)
    local hits = self:Pick(x, y)
    if ( #hits > 0 ) then
        local cycle = self.pickCycle
        local index = 1
        if ( cycle and RealTime() - cycle.time < 1.5 and math.abs(cycle.x - x) + math.abs(cycle.y - y) < 5 ) then
            index = cycle.index % #hits + 1
        end

        index = !bAdd and self:GetSelectedHit(hits) or index
        self.pickCycle = { x = x, y = y, index = index, time = RealTime() }
        local record = hits[index].record
        if ( !EDITOR:SelectHit(record.collection, record.id, bAdd) ) then
            return
        end

        if ( !bAdd and (EDITOR.tool == "move" or EDITOR.tool == "select") ) then
            local _, _, forward = self:GetBasis()
            self:BeginHandle({ kind = "plane", normal = forward, pivot = record.pos, pos = record.pos }, x, y)
        end

        return
    end

    self.rectangle = { x = x, y = y, lastX = x, lastY = y, bAdd = bAdd }
    self:MouseCapture(true)
end

function PANEL:OnCursorMoved(x, y)
    if ( self.bCameraNavigation and !self.navigation and EDITOR.activeViewport == self ) then
        local deltaX, deltaY = x - (self.lastCursorX or x), y - (self.lastCursorY or y)
        EDITOR.camera.ang = Angle(math.Clamp(EDITOR.camera.ang.p + deltaY * 0.2, -89, 89), EDITOR.camera.ang.y - deltaX * 0.2, 0)
    end

    self.lastCursorX, self.lastCursorY = x, y

    if ( self.navigation ) then
        local deltaX = x - self.navigation.x
        local deltaY = y - self.navigation.y
        self.navigation.x, self.navigation.y = x, y

        if ( math.abs(x - self.navigation.startX) + math.abs(y - self.navigation.startY) > CONTEXT_MENU_SLOP ) then
            self.navigation.bPlainRight = false
        end

        if ( self.kind == "perspective" and self.navigation.mode == "look" ) then
            EDITOR.camera.ang = Angle(math.Clamp(EDITOR.camera.ang.p + deltaY * 0.2, -89, 89), EDITOR.camera.ang.y - deltaX * 0.2, 0)
        else
            local right, up = self:GetBasis()
            local units = self:GetZoom()
            if ( self.kind == "perspective" ) then
                local forward = EDITOR.camera.ang:Forward()
                local vertical = self.navigation.mode == "travel" and forward or DIRECTIONS.z
                EDITOR.camera.pos = EDITOR.camera.pos - right * deltaX * units - vertical * deltaY * units
            else
                self.pan = self.pan - right * deltaX * units + up * deltaY * units
            end
        end

        return
    end

    if ( self.gesture ) then
        self:UpdateGesture(x, y)
    elseif ( self.shapeDrag ) then
        self:UpdateShapeDrag(x, y)
    elseif ( self.zoneDrag ) then
        self.zoneDrag.lastX, self.zoneDrag.lastY = x, y
    elseif ( self.rectangle ) then
        self.rectangle.lastX, self.rectangle.lastY = x, y
    elseif ( EDITOR.draft and EDITOR.draft.bPlacement ) then
        local position, angles, bAttached, normal = self:GetPlacementPoint(x, y)
        EDITOR:UpdatePlacement(position, angles, bAttached, normal)
    end
end

function PANEL:OnMouseReleased(button)
    if ( self.navigation and button == self.navigation.button ) then
        local bContextMenu = self.navigation.bPlainRight
        self.navigation = nil
        self.lastCursorX, self.lastCursorY = self:CursorPos()
        self:MouseCapture(false)

        if ( bContextMenu ) then
            self:OpenContextMenu()
        end

        return
    end

    if ( button != MOUSE_LEFT ) then
        return
    end

    if ( self.shapeDrag ) then
        self.shapeDrag = nil
    elseif ( self.zoneDrag ) then
        self:FinishZoneDrag()
    elseif ( self.gesture ) then
        local x, y = self:CursorPos()
        self:UpdateGesture(x, y)
        self.gesture = nil
        EDITOR:CommitDraft()
    elseif ( self.rectangle ) then
        local rectangle = self.rectangle
        local lowX, highX = math.min(rectangle.x, rectangle.lastX), math.max(rectangle.x, rectangle.lastX)
        local lowY, highY = math.min(rectangle.y, rectangle.lastY), math.max(rectangle.y, rectangle.lastY)
        if ( highX - lowX + highY - lowY > 5 ) then
            local targets = {}
            for _, record in ipairs(EDITOR:GetVisibleRecords()) do
                local left, top, right, bottom = self:GetRecordRect(record)
                if ( left and left <= highX and right >= lowX and top <= highY and bottom >= lowY ) then
                    targets[#targets + 1] = { collection = record.collection, id = record.id }
                end
            end

            EDITOR:SelectArea(targets, rectangle.bAdd)
        elseif ( !rectangle.bAdd ) then
            EDITOR:ClearSelection()
        end

        self.rectangle = nil
    end

    self:MouseCapture(false)
end

function PANEL:OnMouseWheeled(delta)
    if ( !EDITOR:IsActive() ) then
        return
    end

    if ( self.kind == "perspective" and (input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL)) ) then
        EDITOR:SetCameraFOV(EDITOR:GetCameraFOV() - delta * FOV_WHEEL_STEP)
    elseif ( self.kind == "perspective" ) then
        EDITOR.cameraFlight = nil
        EDITOR.camera.pos = EDITOR.camera.pos + EDITOR.camera.ang:Forward() * delta * 64
    else
        self.zoomAnchorX, self.zoomAnchorY = self:CursorPos()
        self:SetZoom((self.zoomGoal or self:GetZoom()) * (delta > 0 and 0.8 or 1.25))
    end

    return true
end

--- Finds the part of the zone being drawn under the cursor: an edge or corner to resize, or the inside to move.
---@param x number
---@param y number
---@return table|nil grip `u` and `v` are -1 or 1 for the edge being held and 0 for neither.
function PANEL:PickShapeGrip(x, y)
    local record = EDITOR:GetZoneShape()

    if ( !record or self.kind == "perspective" ) then
        return
    end

    local left, top, right, bottom = self:ProjectBounds(record.mins, record.maxs)
    local reach = math.max(6, ScreenScale(2))

    if ( x < left - reach or x > right + reach or y < top - reach or y > bottom + reach ) then
        return
    end

    local u = math.abs(x - left) <= reach and -1 or (math.abs(x - right) <= reach and 1 or 0)
    local v = math.abs(y - bottom) <= reach and -1 or (math.abs(y - top) <= reach and 1 or 0)

    return { u = u, v = v, bMove = u == 0 and v == 0 }
end

--- Starts dragging the zone being drawn, or begins drawing a new one where the mouse went down.
---@param x number
---@param y number
function PANEL:BeginZoneGesture(x, y)
    local grip = self:PickShapeGrip(x, y)

    if ( grip ) then
        local record = EDITOR:GetZoneShape()
        local basis = BASES[self.kind]
        local origin = self:GetRay(x, y)
        self.shapeDrag = {
            grip = grip,
            mins = Vector(record.mins.x, record.mins.y, record.mins.z),
            maxs = Vector(record.maxs.x, record.maxs.y, record.maxs.z),
            startU = EDITOR:SnapNumber(origin[basis.u]),
            startV = EDITOR:SnapNumber(origin[basis.v]),
        }
    else
        EDITOR:CancelDraft()
        self.zoneDrag = { x = x, y = y, lastX = x, lastY = y }
    end

    self:MouseCapture(true)
end

--- Applies a drag of the zone being drawn along this view's two axes.
---@param x number
---@param y number
function PANEL:UpdateShapeDrag(x, y)
    local drag = self.shapeDrag
    local basis = BASES[self.kind]
    local origin = self:GetRay(x, y)
    local u, v = EDITOR:SnapNumber(origin[basis.u]), EDITOR:SnapNumber(origin[basis.v])
    local mins = Vector(drag.mins.x, drag.mins.y, drag.mins.z)
    local maxs = Vector(drag.maxs.x, drag.maxs.y, drag.maxs.z)
    local grip = drag.grip

    if ( grip.bMove ) then
        local moveU, moveV = u - drag.startU, v - drag.startV
        mins[basis.u], maxs[basis.u] = mins[basis.u] + moveU, maxs[basis.u] + moveU
        mins[basis.v], maxs[basis.v] = mins[basis.v] + moveV, maxs[basis.v] + moveV
    else
        if ( grip.u < 0 ) then
            mins[basis.u] = math.min(u, maxs[basis.u] - 1)
        elseif ( grip.u > 0 ) then
            maxs[basis.u] = math.max(u, mins[basis.u] + 1)
        end

        if ( grip.v < 0 ) then
            mins[basis.v] = math.min(v, maxs[basis.v] - 1)
        elseif ( grip.v > 0 ) then
            maxs[basis.v] = math.max(v, mins[basis.v] + 1)
        end
    end

    EDITOR:PreviewZoneBounds(mins, maxs)
end

--- Returns the snapped world range of a zone being dragged out in this view.
---@return number lowU
---@return number highU
---@return number lowV
---@return number highV
function PANEL:GetZoneDragRange()
    local drag = self.zoneDrag
    local basis = BASES[self.kind]
    local first, last = self:GetRay(drag.x, drag.y), self:GetRay(drag.lastX, drag.lastY)
    local firstU, lastU = EDITOR:SnapNumber(first[basis.u]), EDITOR:SnapNumber(last[basis.u])
    local firstV, lastV = EDITOR:SnapNumber(first[basis.v]), EDITOR:SnapNumber(last[basis.v])

    return math.min(firstU, lastU), math.max(firstU, lastU), math.min(firstV, lastV), math.max(firstV, lastV)
end

--- Returns the point inside the room that a Zone tool click in this view means.
---@param x number
---@param y number
---@return Vector
function PANEL:GetZoneClickPoint(x, y)
    local origin, direction = self:GetRay(x, y)

    if ( self.kind == "perspective" ) then
        local trace = util.TraceLine({ start = origin, endpos = origin + direction * PICK_DISTANCE, mask = MASK_SOLID_BRUSHONLY, filter = LocalPlayer() })
        return trace.Hit and trace.HitPos + trace.HitNormal * 32 or EDITOR.camera.pos
    end

    local basis = BASES[self.kind]
    local point = Vector(EDITOR.camera.pos.x, EDITOR.camera.pos.y, EDITOR.camera.pos.z)
    point[basis.u], point[basis.v] = origin[basis.u], origin[basis.v]

    return point
end

--- Turns a finished Zone tool gesture into a zone: a click fits the room, a drag becomes the box that was drawn.
function PANEL:FinishZoneDrag()
    local drag = self.zoneDrag
    local bClick = self.kind == "perspective" or math.abs(drag.lastX - drag.x) + math.abs(drag.lastY - drag.y) < CONTEXT_MENU_SLOP * 2

    if ( bClick ) then
        self.zoneDrag = nil
        EDITOR:FitZoneAt(self:GetZoneClickPoint(drag.x, drag.y))
        return
    end

    local lowU, highU, lowV, highV = self:GetZoneDragRange()
    self.zoneDrag = nil
    local basis = BASES[self.kind]
    local axis = DEPTH_AXES[self.kind]
    local grid = math.max(tonumber(EDITOR.grid) or 16, 1)
    local point = Vector(EDITOR.camera.pos.x, EDITOR.camera.pos.y, EDITOR.camera.pos.z)
    point[basis.u], point[basis.v] = (lowU + highU) * 0.5, (lowV + highV) * 0.5
    local low, high = EDITOR:GetZoneDepth(axis, point)
    local mins, maxs = Vector(0, 0, 0), Vector(0, 0, 0)
    mins[basis.u], maxs[basis.u] = lowU, math.max(highU, lowU + grid)
    mins[basis.v], maxs[basis.v] = lowV, math.max(highV, lowV + grid)
    mins[axis], maxs[axis] = low, math.max(high, low + grid)
    EDITOR:DrawZone(mins, maxs)
end

--- Selects what was right-clicked if it is not already selected, then offers the object menu.
function PANEL:OpenContextMenu()
    if ( !IsValid(EDITOR.frame) or EDITOR.draft and EDITOR.draft.bPlacement ) then
        return
    end

    local x, y = self:CursorPos()
    local hit = self:Pick(x, y)[1]

    if ( hit and !(EDITOR.selection and EDITOR.selection[EDITOR:Key(hit.record.collection, hit.record.id)]) ) then
        EDITOR:SelectHit(hit.record.collection, hit.record.id, false)
    end

    EDITOR.frame:OpenViewportMenu(self)
end

function PANEL:Think()
    if ( !EDITOR:IsActive() or !self:IsVisible() ) then
        if ( self.gesture ) then
            EDITOR:CancelDraft()
        end

        self.gesture = nil
        self.navigation = nil
        self.rectangle = nil
        self.zoneDrag, self.shapeDrag = nil, nil
        self.bCameraNavigation = false
        self:MouseCapture(false)
        return
    end

    self:StepFlight()
    self:StepZoom()
    self:UpdateHover()
    local bTyping = EDITOR:IsTyping()
    if ( self.kind == "perspective" and EDITOR.activeViewport == self and !bTyping and (self.bCameraNavigation or (self.navigation and self.navigation.mode == "look")) ) then
        local direction = Vector(0, 0, 0)
        local angles = EDITOR.camera.ang
        if ( input.IsKeyDown(KEY_W) ) then
            direction = direction + angles:Forward()
        end

        if ( input.IsKeyDown(KEY_S) ) then
            direction = direction - angles:Forward()
        end

        if ( input.IsKeyDown(KEY_D) ) then
            direction = direction + angles:Right()
        end

        if ( input.IsKeyDown(KEY_A) ) then
            direction = direction - angles:Right()
        end

        if ( input.IsKeyDown(KEY_E) ) then
            direction = direction + DIRECTIONS.z
        end

        if ( input.IsKeyDown(KEY_Q) ) then
            direction = direction - DIRECTIONS.z
        end

        local speed = input.IsKeyDown(KEY_LSHIFT) and 1200 or 400

        if ( direction:LengthSqr() > 0 ) then
            EDITOR.cameraFlight = nil
            EDITOR.camera.pos = EDITOR.camera.pos + direction:GetNormalized() * speed * math.min(RealFrameTime(), 0.05)
        end
    end
end

function PANEL:OnRemove()
    self:MouseCapture(false)

    if ( self.gesture ) then
        EDITOR:CancelDraft()
    end

    if ( EDITOR.perspectiveViewport == self ) then
        EDITOR.perspectiveViewport = nil
    end
end

--- Handles Hammer view controls and forwards workspace shortcuts while gestures hold focus. A forwarded key is reported as handled, because VGUI otherwise passes it up to the workspace a second time.
---@return boolean|nil bHandled
function PANEL:OnKeyCodePressed(key)
    local bModified = input.IsKeyDown(KEY_LCONTROL) or input.IsKeyDown(KEY_RCONTROL) or input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT) or input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)
    if ( !bModified and key == KEY_Z and self.kind == "perspective" ) then
        self:SetCameraNavigation(!self.bCameraNavigation)
        return
    end

    if ( !bModified and (key == KEY_PAGEUP or key == KEY_PAGEDOWN) ) then
        local x, y = self:CursorPos()
        local hits = self:Pick(x, y)
        if ( #hits > 0 ) then
            local step = key == KEY_PAGEUP and -1 or 1
            local index = ((self.pickCycle and self.pickCycle.index or 1) - 1 + step) % #hits + 1
            self.pickCycle = { x = x, y = y, index = index, time = RealTime() }
            local record = hits[index].record
            local members = EDITOR:GetSelectionMembers(record.collection, record.id)
            EDITOR:ApplySelectionMembers(members, true, true)
        end

        return
    end

    local bZoomModified = input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT) or input.IsKeyDown(KEY_LALT) or input.IsKeyDown(KEY_RALT)
    if ( !bZoomModified and self.kind != "perspective" ) then
        if ( !bModified and key == KEY_TAB ) then
            self:SetEditorView(({ top = "side", side = "front", front = "top" })[self.kind])
            return
        elseif ( key == KEY_PAD_PLUS or key == KEY_PAD_MINUS ) then
            self:OnMouseWheeled(key == KEY_PAD_PLUS and 1 or -1)
            return
        elseif ( key >= KEY_1 and key <= KEY_9 ) then
            self.zoomAnchorX, self.zoomAnchorY = nil, nil
            self:SetZoom(0.125 * 2 ^ (key - KEY_1))
            return
        elseif ( key >= KEY_PAD_1 and key <= KEY_PAD_9 ) then
            self.zoomAnchorX, self.zoomAnchorY = nil, nil
            self:SetZoom(0.125 * 2 ^ (key - KEY_PAD_1))
            return
        end
    end

    if ( IsValid(EDITOR.frame) and isfunction(EDITOR.frame.OnKeyCodePressed) ) then
        EDITOR.frame:OnKeyCodePressed(key)
        return true
    end
end

--- Draws projected authored bounds and radial geometry inside one panel.
function PANEL:DrawRecord(record, color)
    local geometry = EDITOR:GetPreviewGeometry(record)
    if ( geometry and geometry.bValid == false ) then
        color = ERROR_COLOR
    end

    surface.SetDrawColor(color)

    if ( geometry ) then
        for _, line in ipairs(geometry.lines or {}) do
            local first = self:Project(LocalToWorld(line[1], angle_zero, record.pos, record.ang or angle_zero))
            local last = self:Project(LocalToWorld(line[2], angle_zero, record.pos, record.ang or angle_zero))
            if ( first and last ) then
                surface.DrawLine(first.x, first.y, last.x, last.y)
            end
        end

        if ( geometry.reason ) then
            local point = self:Project(record.pos)
            if ( point ) then
                draw.SimpleText(marauth.language:Translate(geometry.reason), "marauth.builder.editor.caption", point.x + 12, point.y + 12, color)
            end
        end
    end

    if ( self.kind != "perspective" ) then
        local projection = self:GetOrthoProjection()
        local scale, u, v = projection.scale, projection.u, projection.v
        local offsetX, offsetY = projection.offsetX, projection.offsetY
        if ( record.collection == "zones" and record.type != "box" ) then
            local centerX, centerY = offsetX + record.pos[u] * scale, offsetY - record.pos[v] * scale
            local radius = math.max(record.radius or 0, 8) * scale
            local lastX, lastY = centerX + radius, centerY
            for index = 1, 32 do
                local angle = index / 32 * math.pi * 2
                local x, y = centerX + math.cos(angle) * radius, centerY - math.sin(angle) * radius
                surface.DrawLine(lastX, lastY, x, y)
                lastX, lastY = x, y
            end

            return
        end

        local corners = EDITOR:GetCorners(record)
        for _, pair in ipairs(EDGE_PAIRS) do
            local first, last = corners[pair[1]], corners[pair[2]]
            local firstX, firstY = offsetX + first[u] * scale, offsetY - first[v] * scale
            local lastX, lastY = offsetX + last[u] * scale, offsetY - last[v] * scale
            if ( firstX != lastX or firstY != lastY ) then
                surface.DrawLine(firstX, firstY, lastX, lastY)
            end
        end

        return
    end

    if ( record.collection == "zones" and record.type != "box" ) then
        local right, up = self:GetBasis()
        local radius = math.max(record.radius or 0, 8)
        local last

        for i = 0, 32 do
            local angle = i / 32 * math.pi * 2
            local screen = self:Project(record.pos + (right * math.cos(angle) + up * math.sin(angle)) * radius)
            if ( screen and last ) then
                surface.DrawLine(last.x, last.y, screen.x, screen.y)
            end

            last = screen
        end

        return
    end

    local corners = EDITOR:GetCorners(record)
    for _, pair in ipairs(EDGE_PAIRS) do
        local first = self:Project(corners[pair[1]])
        local last = self:Project(corners[pair[2]])
        if ( first and last ) then
            surface.DrawLine(first.x, first.y, last.x, last.y)
        end
    end
end

--- Draws one family of evenly spaced grid lines.
---@param offsetX number Screen position of world zero on the horizontal axis.
---@param offsetY number
---@param pixels number Screen distance between lines.
---@param w number
---@param h number
---@param color Color
local function DrawGridLines(offsetX, offsetY, pixels, w, h, color)
    for x = offsetX % pixels, w, pixels do
        marauth.render().Rect(math.floor(x), 0, 1, h):Color(color.r, color.g, color.b, 255):Draw()
    end

    for y = offsetY % pixels, h, pixels do
        marauth.render().Rect(0, math.floor(y), w, 1):Color(color.r, color.g, color.b, 255):Draw()
    end
end

--- Draws Hammer's grid: minor lines, a brighter line every 64 units, burnt orange at 1024 and teal axes through the origin, thinning itself as the view zooms out.
function PANEL:DrawGrid(w, h)
    if ( EDITOR.bShowGrid == false ) then
        return
    end

    local right, up = self:GetBasis()
    local center = self:GetCenter()
    local zoom = self:GetZoom()
    local spacing = math.max(EDITOR.grid or 16, 1)
    while ( spacing / zoom < GRID_MINIMUM_PIXELS ) do
        spacing = spacing * 2
    end

    local offsetX = w * 0.5 - center:Dot(right) / zoom
    local offsetY = h * 0.5 + center:Dot(up) / zoom
    DrawGridLines(offsetX, offsetY, spacing / zoom, w, h, GRID_MINOR)
    local majorUnits = math.max(64, spacing * 8)

    if ( majorUnits < GRID_BLOCK_UNITS ) then
        DrawGridLines(offsetX, offsetY, majorUnits / zoom, w, h, GRID_MAJOR)
    end

    if ( GRID_BLOCK_UNITS / zoom >= GRID_MINIMUM_PIXELS * 2 ) then
        DrawGridLines(offsetX, offsetY, GRID_BLOCK_UNITS / zoom, w, h, GRID_BLOCK)
    end

    if ( offsetX >= 0 and offsetX <= w ) then
        marauth.render().Rect(math.floor(offsetX), 0, 1, h):Color(GRID_ORIGIN.r, GRID_ORIGIN.g, GRID_ORIGIN.b, 255):Draw()
    end

    if ( offsetY >= 0 and offsetY <= h ) then
        marauth.render().Rect(0, math.floor(offsetY), w, 1):Color(GRID_ORIGIN.r, GRID_ORIGIN.g, GRID_ORIGIN.b, 255):Draw()
    end
end

--- Reuses candidate storage and selects nearby cells or a representative wide-map sample.
function PANEL:GetReferenceCache(reference, lowU, highU, lowV, highV, zoom)
    local cache = self.referenceCache
    if ( !cache ) then
        cache = { edges = {}, buildingEdges = {}, lists = {}, seen = {}, stamp = 0 }
        self.referenceCache = cache
    end

    local bSameView = cache.format == 2 and cache.reference == reference and cache.kind == self.kind and cache.lowU == lowU and cache.highU == highU and cache.lowV == lowV and cache.highV == highV and cache.zoom == zoom

    if ( bSameView and (cache.sourceCount == #reference.edges or !cache.bComplete or SysTime() < cache.nextRefresh) ) then
        return cache
    end

    cache.buildingEdges = cache.buildingEdges or {}

    if ( cache.reference != reference ) then
        for index = #cache.edges, 1, -1 do
            cache.edges[index] = nil
        end
    end

    for index = #cache.buildingEdges, 1, -1 do
        cache.buildingEdges[index] = nil
    end

    for index = #cache.lists, 1, -1 do
        cache.lists[index] = nil
    end

    cache.format = 2
    cache.kind = self.kind
    cache.reference = reference
    cache.sourceCount = #reference.edges
    cache.nextRefresh = SysTime() + 0.2
    cache.lowU, cache.highU, cache.lowV, cache.highV = lowU, highU, lowV, highV
    cache.zoom = zoom
    cache.stamp = cache.stamp + 1
    cache.scanned = 0
    cache.cursor = 0
    cache.listCursor = 1
    cache.entryCursor = 1
    cache.maxListLength = 0
    cache.bComplete = false
    cache.bGlobal = (highU - lowU + 1) * (highV - lowV + 1) > 1024
    cache.sampleCount = math.min(cache.sourceCount, REFERENCE_CANDIDATE_LIMIT)
    if ( cache.bGlobal ) then
        local step = math.max(1, math.floor(cache.sampleCount * 0.61803398875))
        while ( cache.sampleCount > 1 ) do
            local first, last = step, cache.sampleCount
            while ( last > 0 ) do
                first, last = last, first % last
            end

            if ( first == 1 ) then
                break
            end

            step = step + 1
        end

        cache.sampleStep = step
        return cache
    end

    local middleU, middleV = math.floor((lowU + highU) * 0.5), math.floor((lowV + highV) * 0.5)
    local columns = reference.indexes[self.kind]
    for i = 0, highU - lowU do
        local u = middleU + (i % 2 == 0 and -i * 0.5 or (i + 1) * 0.5)
        local column = columns[u]
        if ( !column ) then
            continue
        end

        for j = 0, highV - lowV do
            local v = middleV + (j % 2 == 0 and -j * 0.5 or (j + 1) * 0.5)
            local list = column[v]
            if ( list ) then
                cache.lists[#cache.lists + 1] = list
                cache.maxListLength = math.max(cache.maxListLength, #list)
            end
        end
    end

    local large = reference.large[self.kind]
    if ( #large > 0 ) then
        cache.lists[#cache.lists + 1] = large
        cache.maxListLength = math.max(cache.maxListLength, #large)
    end

    return cache
end

--- Publishes a complete candidate batch without clearing outlines while its replacement builds.
---@param cache table
function PANEL:FinishReferenceCandidates(cache)
    cache.edges, cache.buildingEdges = cache.buildingEdges, cache.edges
    cache.bComplete = true
    cache.displaySourceCount = cache.sourceCount
    cache.generation = (cache.generation or 0) + 1
end

--- Advances candidate discovery within a short independent budget for each orthographic view.
function PANEL:BuildReferenceCandidates(cache, basis)
    if ( cache.bComplete ) then
        return
    end

    local deadline = SysTime() + REFERENCE_VIEW_BUDGET
    local processed = 0
    local minimumLength = (cache.zoom * 0.1) ^ 2
    local lowU, highU = cache.lowU * REFERENCE_CELL, (cache.highU + 1) * REFERENCE_CELL
    local lowV, highV = cache.lowV * REFERENCE_CELL, (cache.highV + 1) * REFERENCE_CELL
    while ( processed < REFERENCE_BATCH_LIMIT and SysTime() < deadline ) do
        local edge

        if ( cache.bGlobal ) then
            if ( cache.cursor >= cache.sampleCount ) then
                self:FinishReferenceCandidates(cache)
                return
            end

            local rank = cache.cursor * cache.sampleStep % cache.sampleCount
            edge = cache.reference.edges[math.floor(rank * cache.sourceCount / cache.sampleCount) + 1]
            cache.cursor = cache.cursor + 1
        else
            if ( cache.entryCursor > cache.maxListLength or #cache.lists == 0 ) then
                self:FinishReferenceCandidates(cache)
                return
            end

            edge = cache.lists[cache.listCursor][cache.entryCursor]
            cache.listCursor = cache.listCursor + 1
            if ( cache.listCursor > #cache.lists ) then
                cache.listCursor = 1
                cache.entryCursor = cache.entryCursor + 1
            end
        end

        processed = processed + 1
        cache.scanned = cache.scanned + 1

        if ( edge and cache.seen[edge.index] != cache.stamp ) then
            cache.seen[edge.index] = cache.stamp
            local firstU, firstV = edge.first[basis.u], edge.first[basis.v]
            local lastU, lastV = edge.last[basis.u], edge.last[basis.v]
            if ( (lastU - firstU) ^ 2 + (lastV - firstV) ^ 2 >= minimumLength and math.max(firstU, lastU) >= lowU and math.min(firstU, lastU) <= highU and math.max(firstV, lastV) >= lowV and math.min(firstV, lastV) <= highV ) then
                cache.buildingEdges[#cache.buildingEdges + 1] = edge
            end
        end

        if ( cache.scanned >= REFERENCE_CANDIDATE_LIMIT or #cache.buildingEdges >= VISIBLE_EDGE_LIMIT ) then
            self:FinishReferenceCandidates(cache)
            return
        end
    end
end

--- Reuses scalar screen coordinates until the displayed outlines or view transform change.
---@param cache table
---@param basis table
function PANEL:ProjectReferenceEdges(cache, basis, w, h, centerU, centerV, zoom)
    if ( cache.lineEdges == cache.edges and cache.lineReference == cache.reference and cache.lineGeneration == cache.generation and cache.lineKind == self.kind and cache.lineWidth == w and cache.lineHeight == h and cache.lineCenterU == centerU and cache.lineCenterV == centerV and cache.lineZoom == zoom ) then
        return
    end

    local lines = cache.lines or {}
    local scale = 1 / zoom
    local offsetX, offsetY = w * 0.5 - centerU * scale, h * 0.5 + centerV * scale
    local count = 0

    for index, edge in ipairs(cache.edges) do
        if ( index > VISIBLE_EDGE_LIMIT ) then
            break
        end

        local firstX, firstY = offsetX + edge.first[basis.u] * scale, offsetY - edge.first[basis.v] * scale
        local lastX, lastY = offsetX + edge.last[basis.u] * scale, offsetY - edge.last[basis.v] * scale

        if ( math.max(firstX, lastX) < 0 or math.min(firstX, lastX) > w or math.max(firstY, lastY) < 0 or math.min(firstY, lastY) > h ) then
            continue
        end

        local offset = count * 4
        lines[offset + 1], lines[offset + 2] = firstX, firstY
        lines[offset + 3], lines[offset + 4] = lastX, lastY
        count = count + 1
    end

    for index = #lines, count * 4 + 1, -1 do
        lines[index] = nil
    end

    cache.lines = lines
    cache.lineCount = count
    cache.lineEdges = cache.edges
    cache.lineReference = cache.reference
    cache.lineGeneration = cache.generation
    cache.lineKind = self.kind
    cache.lineWidth, cache.lineHeight = w, h
    cache.lineCenterU, cache.lineCenterV = centerU, centerV
    cache.lineZoom = zoom
    cache.projectionRevision = (cache.projectionRevision or 0) + 1
end

--- Draws a stable candidate batch with scalar projection and a fixed maximum edge count.
function PANEL:DrawReference(w, h)
    if ( !EDITOR:IsTypeVisible("map") ) then
        return
    end

    local reference = EDITOR.reference
    if ( !reference or reference.format != 3 ) then
        return
    end

    local basis = BASES[self.kind]
    local center = self:GetCenter()
    local centerU, centerV = center[basis.u], center[basis.v]
    local zoom = self:GetZoom()
    local lowU = math.floor((centerU - w * 0.5 * zoom) / REFERENCE_CELL)
    local highU = math.floor((centerU + w * 0.5 * zoom) / REFERENCE_CELL)
    local lowV = math.floor((centerV - h * 0.5 * zoom) / REFERENCE_CELL)
    local highV = math.floor((centerV + h * 0.5 * zoom) / REFERENCE_CELL)
    local cache = self:GetReferenceCache(reference, lowU, highU, lowV, highV, zoom)
    self:BuildReferenceCandidates(cache, basis)
    self:ProjectReferenceEdges(cache, basis, w, h, centerU, centerV, zoom)
    surface.SetDrawColor(REFERENCE_COLOR)

    for index = 1, cache.lineCount do
        local offset = (index - 1) * 4
        surface.DrawLine(cache.lines[offset + 1], cache.lines[offset + 2], cache.lines[offset + 3], cache.lines[offset + 4])
    end

    cache.drawn = cache.lineCount
end

--- Distinguishes authored object types while keeping inactive layer records visible.
function PANEL:GetRecordColor(record, bSelected)
    if ( bSelected ) then
        return SELECTED_COLOR
    end

    if ( record.error ) then
        return ERROR_COLOR
    end

    local typeID = ui.GetRecordType(record)

    return record._active == false and INACTIVE_COLORS[typeID] or TYPE_COLORS[typeID]
end

--- Marks an object's centre with Hammer's small cross once it is large enough on screen to need one.
---@param record table
---@param color Color
---@param left number
---@param top number
---@param right number
---@param bottom number
function PANEL:DrawCenterMark(record, color, left, top, right, bottom)
    if ( right - left < 10 or bottom - top < 10 ) then
        return
    end

    local projection = self:GetOrthoProjection()
    local x = math.floor(projection.offsetX + record.pos[projection.u] * projection.scale)
    local y = math.floor(projection.offsetY - record.pos[projection.v] * projection.scale)
    local size = math.max(2, math.floor(ScreenScale(0.8)))
    surface.SetDrawColor(color.r, color.g, color.b, 255)
    surface.DrawLine(x - size, y - size, x + size + 1, y + size + 1)
    surface.DrawLine(x - size, y + size, x + size + 1, y - size - 1)
end

local hoverColor = {}

--- Draws selection-aware wire geometry and local previews.
function PANEL:DrawObjects(w, h)
    if ( self.kind == "perspective" ) then
        return
    end

    local draft = EDITOR.draft
    if ( draft and !draft.recordIndex ) then
        EDITOR:IndexDraftRecords()
    end

    local draftKeys = draft and draft.recordIndex or {}
    for _, record in ipairs(EDITOR:GetVisibleRecords()) do
        local key = EDITOR:Key(record.collection, record.id)
        if ( draftKeys[key] ) then
            continue
        end

        local selected = EDITOR.selection and EDITOR.selection[key]
        local left, top, right, bottom = self:GetRecordRect(record)
        if ( !left or right < 0 or left > w or bottom < 0 or top > h ) then
            continue
        end

        local color = self:GetRecordColor(record, selected != nil)

        if ( record == self.hoverRecord and !selected ) then
            color = ui.Mix(color, MARAUTH_COLOR_WHITE, 0.55, hoverColor)
        end

        self:DrawRecord(record, color)
        self:DrawCenterMark(record, color, left, top, right, bottom)
    end

    for _, record in ipairs(EDITOR.draft and EDITOR.draft.records or {}) do
        self:DrawRecord(record, PREVIEW_COLOR)
    end
end

--- Projects a world box to this view's screen rectangle.
---@param mins Vector
---@param maxs Vector
---@return number|nil left
---@return number top
---@return number right
---@return number bottom
function PANEL:ProjectBounds(mins, maxs)
    if ( self.kind != "perspective" ) then
        local projection = self:GetOrthoProjection()
        return projection.offsetX + mins[projection.u] * projection.scale, projection.offsetY - maxs[projection.v] * projection.scale,
            projection.offsetX + maxs[projection.u] * projection.scale, projection.offsetY - mins[projection.v] * projection.scale
    end

    local lowX, lowY, highX, highY = math.huge, math.huge, -math.huge, -math.huge

    for x = 0, 1 do
        for y = 0, 1 do
            for z = 0, 1 do
                local screen = self:Project(Vector(x == 0 and mins.x or maxs.x, y == 0 and mins.y or maxs.y, z == 0 and mins.z or maxs.z))

                if ( screen ) then
                    lowX, lowY = math.min(lowX, screen.x), math.min(lowY, screen.y)
                    highX, highY = math.max(highX, screen.x), math.max(highY, screen.y)
                end
            end
        end
    end

    if ( lowX == math.huge ) then
        return
    end

    return lowX, lowY, highX, highY
end

--- Draws a small number on a dark plate.
---@param text string
---@param x number
---@param y number
---@param color Color
local function DrawTag(text, x, y, color)
    surface.SetFont("marauth.builder.editor.key")
    local wide, tall = surface.GetTextSize(text)
    local pad = ScreenScale(0.8)
    ui.Rect(x - wide / 2 - pad, y - tall / 2, wide + pad * 2, tall, LABEL_PLATE)
    draw.SimpleText(text, "marauth.builder.editor.key", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Draws the selection's marching dashed bounds with its size, plus a brief settling pulse after it changes.
function PANEL:DrawSelectionFrame()
    local mins, maxs = EDITOR:GetSelectionBounds()

    if ( !mins ) then
        return
    end

    local left, top, right, bottom = self:ProjectBounds(mins, maxs)

    if ( !left ) then
        return
    end

    local x, y = math.floor(left), math.floor(top)
    local wide, tall = math.ceil(right - left), math.ceil(bottom - top)
    local phase = ui.HasMotion() and RealTime() * ScreenScale(5) or 0
    local clipW, clipH = self:GetSize()
    ui.DashedRect(x, y, wide, tall, BOUNDS_COLOR, phase, clipW, clipH)
    local pulse = 1 - ui.EaseOut(ui.Progress(EDITOR.selectionChangedAt, 0.32))

    if ( pulse > 0 ) then
        local pad = math.floor(ScreenScale(5) * pulse)
        marauth.render().Rect(x - pad, y - pad, wide + pad * 2, tall + pad * 2):Outline(1):Color(BOUNDS_COLOR.r, BOUNDS_COLOR.g, BOUNDS_COLOR.b, 200 * pulse):Draw()
    end

    if ( self.kind == "perspective" ) then
        return
    end

    local basis = BASES[self.kind]
    local gap = ScreenScale(3.5)
    DrawTag(tostring(math.Round(maxs[basis.u] - mins[basis.u])), x + wide / 2, y - gap, BOUNDS_COLOR)
    DrawTag(tostring(math.Round(maxs[basis.v] - mins[basis.v])), x + wide + gap * 1.6, y + tall / 2, BOUNDS_COLOR)
end

--- Draws the short-lived flourishes that acknowledge a saved, rejected or deleted edit.
function PANEL:DrawEffects()
    for _, effect in ipairs(EDITOR.effects or {}) do
        local left, top, right, bottom = self:ProjectBounds(effect.mins, effect.maxs)

        if ( !left ) then
            continue
        end

        local fraction = ui.Progress(effect.startedAt, EFFECT_TIMES[effect.kind])
        local color = effect.color
        local alpha = 255 * (1 - fraction)
        local x, y, wide, tall = math.floor(left), math.floor(top), math.ceil(right - left), math.ceil(bottom - top)

        if ( effect.kind == "delete" ) then
            local shrink = ui.EaseOut(fraction) * 0.5
            marauth.render().Rect(x + wide * shrink, y + tall * shrink, wide * (1 - shrink * 2), tall * (1 - shrink * 2)):Outline(1):Color(color.r, color.g, color.b, alpha):Draw()
        elseif ( effect.kind == "reject" ) then
            local shake = math.sin(fraction * math.pi * 6) * ScreenScale(1.2) * (1 - fraction)
            marauth.render().Rect(x + shake, y, wide, tall):Outline(2):Color(color.r, color.g, color.b, alpha):Draw()
        else
            local pad = math.floor(ScreenScale(7) * ui.EaseOut(fraction))
            marauth.render().Rect(x - pad, y - pad, wide + pad * 2, tall + pad * 2):Outline(1):Color(color.r, color.g, color.b, alpha):Draw()
            marauth.render().Rect(x, y, wide, tall):Color(color.r, color.g, color.b, alpha * (1 - fraction) * 0.14):Draw()
        end
    end
end

--- Reuses scalar ring segments until their geometry or viewport projection changes.
function PANEL:GetRotationLines(handles)
    local cache = self.rotationLines
    local width, height = self:GetSize()
    local projection, position, angles

    if ( self.kind != "perspective" ) then
        projection = self:GetOrthoProjection(width, height)

        if ( cache and cache.handles == handles and cache.kind == self.kind and cache.offsetX == projection.offsetX and cache.offsetY == projection.offsetY and cache.scale == projection.scale ) then
            return cache.lines
        end
    else
        position, angles = EDITOR.camera.pos, EDITOR.camera.ang

        if ( cache and cache.handles == handles and cache.kind == self.kind and cache.width == width and cache.height == height and cache.x == position.x and cache.y == position.y and cache.z == position.z and cache.p == angles.p and cache.yaw == angles.y and cache.r == angles.r ) then
            return cache.lines
        end
    end

    local right, up, forward, scaleX, scaleY

    if ( self.kind == "perspective" ) then
        right, up, forward = self:GetBasis()
        scaleX, scaleY = self:GetProjectionScale()
    end

    local lines = {}

    for handleIndex, handle in ipairs(handles) do
        local segments = {}
        local lastX, lastY

        for _, point in ipairs(handle.points) do
            local x, y

            if ( projection ) then
                x, y = projection.offsetX + point[projection.u] * projection.scale, projection.offsetY - point[projection.v] * projection.scale
            else
                local deltaX, deltaY, deltaZ = point.x - position.x, point.y - position.y, point.z - position.z
                local depth = deltaX * forward.x + deltaY * forward.y + deltaZ * forward.z

                if ( depth > 1 ) then
                    x = width * 0.5 + (deltaX * right.x + deltaY * right.y + deltaZ * right.z) * scaleX / depth
                    y = height * 0.5 - (deltaX * up.x + deltaY * up.y + deltaZ * up.z) * scaleY / depth
                end
            end

            if ( x and lastX ) then
                segments[#segments + 1] = lastX
                segments[#segments + 1] = lastY
                segments[#segments + 1] = x
                segments[#segments + 1] = y
            end

            lastX, lastY = x, y
        end

        lines[handleIndex] = segments
    end

    cache = { handles = handles, kind = self.kind, lines = lines }

    if ( projection ) then
        cache.offsetX, cache.offsetY, cache.scale = projection.offsetX, projection.offsetY, projection.scale
    else
        cache.width, cache.height = width, height
        cache.x, cache.y, cache.z = position.x, position.y, position.z
        cache.p, cache.yaw, cache.r = angles.p, angles.y, angles.r
    end

    self.rotationLines = cache

    return lines
end

--- Draws one of Hammer's square drag handles.
---@param x number
---@param y number
---@param color Color
local function DrawHandleSquare(x, y, color)
    local size = math.max(3, math.floor(ScreenScale(1.1)))
    x, y = math.floor(x), math.floor(y)
    ui.Rect(x - size - 1, y - size - 1, size * 2 + 3, size * 2 + 3, HANDLE_EDGE)
    ui.Rect(x - size, y - size, size * 2 + 1, size * 2 + 1, color)
end

--- Draws the box being dragged out with the Zone tool and its size, and the handles of a drawn zone.
function PANEL:DrawZoneOverlay()
    if ( self.kind == "perspective" ) then
        return
    end

    if ( self.zoneDrag ) then
        local basis = BASES[self.kind]
        local lowU, highU, lowV, highV = self:GetZoneDragRange()
        local projection = self:GetOrthoProjection()
        local x = math.floor(projection.offsetX + lowU * projection.scale)
        local y = math.floor(projection.offsetY - highV * projection.scale)
        local wide = math.ceil((highU - lowU) * projection.scale)
        local tall = math.ceil((highV - lowV) * projection.scale)
        ui.Rect(x, y, wide, tall, RECTANGLE_FILL)
        ui.DashedRect(x, y, wide, tall, BOUNDS_COLOR, ui.HasMotion() and RealTime() * ScreenScale(5) or 0, self:GetWide(), self:GetTall())
        local gap = ScreenScale(3.5)
        DrawTag(tostring(math.Round(highU - lowU)), x + wide / 2, y - gap, BOUNDS_COLOR)
        DrawTag(tostring(math.Round(highV - lowV)), x + wide + gap * 1.6, y + tall / 2, BOUNDS_COLOR)
        return
    end

    local record = EDITOR:GetZoneShape()

    if ( !record ) then
        return
    end

    local left, top, right, bottom = self:ProjectBounds(record.mins, record.maxs)
    local middleX, middleY = (left + right) * 0.5, (top + bottom) * 0.5
    DrawHandleSquare(left, top, HANDLE_FILL)
    DrawHandleSquare(middleX, top, HANDLE_FILL)
    DrawHandleSquare(right, top, HANDLE_FILL)
    DrawHandleSquare(left, middleY, HANDLE_FILL)
    DrawHandleSquare(right, middleY, HANDLE_FILL)
    DrawHandleSquare(left, bottom, HANDLE_FILL)
    DrawHandleSquare(middleX, bottom, HANDLE_FILL)
    DrawHandleSquare(right, bottom, HANDLE_FILL)
end

--- Draws axis lines, rotation rings, and face or corner controls in viewport pixels.
function PANEL:DrawHandles()
    local handles = self:GetHandles()
    local rotationLines = handles[1] and handles[1].points and self:GetRotationLines(handles)

    for handleIndex, handle in ipairs(handles) do
        local color = AXIS_COLORS[handle.axis] or HANDLE_FILL
        surface.SetDrawColor(color)

        if ( handle.points ) then
            local segments = rotationLines[handleIndex]

            for index = 1, #segments, 4 do
                surface.DrawLine(segments[index], segments[index + 1], segments[index + 2], segments[index + 3])
            end
        else
            local screen, pivot = self:Project(handle.pos), self:Project(handle.pivot)
            if ( screen and pivot ) then
                if ( handle.kind == "axis" ) then
                    surface.DrawLine(pivot.x, pivot.y, screen.x, screen.y)
                    draw.SimpleText(string.upper(handle.axis), "marauth.builder.editor.key", screen.x + ScreenScale(2), screen.y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                end

                DrawHandleSquare(screen.x, screen.y, handle.kind == "plane" and BOUNDS_COLOR or color)
            end
        end
    end
end

--- Shows which way the view looks, as two short tinted axes in the corner.
---@param h number
function PANEL:DrawAxisMark(h)
    local basis = BASES[self.kind]

    if ( !basis ) then
        return
    end

    local size = ScreenScale(6)
    local x, y = ScreenScale(3), h - ScreenScale(3)
    local horizontal, vertical = AXIS_COLORS[basis.u], AXIS_COLORS[basis.v]
    ui.Rect(x, y, size, 1, horizontal)
    ui.Rect(x, y - size, 1, size, vertical)
    draw.SimpleText(basis.u, "marauth.builder.editor.key", x + size + ScreenScale(1), y, horizontal, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(basis.v, "marauth.builder.editor.key", x, y - size - ScreenScale(0.5), vertical, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
end

--- Draws the cursor's full-view crosshair and names the object under it.
---@param w number
---@param h number
function PANEL:DrawCursorOverlay(w, h)
    if ( self.kind == "perspective" or !self:IsHovered() ) then
        return
    end

    local x, y = self:CursorPos()
    marauth.render.Draw(0, x, 0, 1, h, CROSSHAIR_COLOR)
    marauth.render.Draw(0, 0, y, w, 1, CROSSHAIR_COLOR)
    local record = self.hoverRecord

    if ( record and !self.gesture and !self.rectangle ) then
        local name = tostring(record.name or record.class or record.id)
        local _, color = ui.GetRecordGlyph(record)
        surface.SetFont("marauth.builder.editor.key")
        local wide = surface.GetTextSize(name)
        DrawTag(name, math.Clamp(x + wide / 2 + ScreenScale(5), wide / 2 + 4, w - wide / 2 - 4), math.max(y - ScreenScale(4), ScreenScale(4)), color)
    end
end

--- Fades the view in from black with hairlines opening from its centre.
---@param w number
---@param h number
function PANEL:DrawReveal(w, h)
    if ( !self.revealAt ) then
        return
    end

    local fraction = ui.Ease(ui.Progress(self.revealAt, REVEAL_TIME))

    if ( fraction >= 1 ) then
        self.revealAt = nil
        return
    end

    marauth.render().Rect(0, 0, w, h):Color(0, 0, 0, 255 * (1 - fraction)):Draw()
    local centerX, centerY = math.floor(w / 2), math.floor(h / 2)
    marauth.render().Rect(centerX - centerX * fraction, centerY, w * fraction, 1):Color(VIEW_ACTIVE.r, VIEW_ACTIVE.g, VIEW_ACTIVE.b, 200 * (1 - fraction)):Draw()
    marauth.render().Rect(centerX, centerY - centerY * fraction, 1, h * fraction):Color(VIEW_ACTIVE.r, VIEW_ACTIVE.g, VIEW_ACTIVE.b, 200 * (1 - fraction)):Draw()
end

--- Blits the previously rendered camera without changing VGUI's matrices or viewport.
function PANEL:DrawPerspective(w, h)
    if ( !EDITOR.cameraMaterial or !EDITOR.bCameraReady ) then
        return
    end

    surface.SetDrawColor(MARAUTH_COLOR_WHITE)
    surface.SetMaterial(EDITOR.cameraMaterial)
    surface.DrawTexturedRectUV(0, 0, w, h, 0, 0, EDITOR.cameraWidth / EDITOR.cameraTarget:Width(), EDITOR.cameraHeight / EDITOR.cameraTarget:Height())
end

function PANEL:Paint(w, h)
    if ( !EDITOR:IsActive() or w < 1 or h < 1 ) then
        return
    end

    EDITOR:SampleActivePreview()
    ui.Rect(0, 0, w, h, VIEW_BACKGROUND)

    if ( self.kind == "perspective" ) then
        self:DrawPerspective(w, h)
    else
        self:DrawGrid(w, h)
        self:DrawReference(w, h)
    end

    self:DrawObjects(w, h)

    if ( self.kind != "perspective" and EDITOR.DrawCameraGuide ) then
        EDITOR:DrawCameraGuide(self, w, h)
    end

    self:DrawSelectionFrame()
    self:DrawHandles()
    self:DrawZoneOverlay()
    self:DrawEffects()

    if ( self.rectangle ) then
        local rectangle = self.rectangle
        local x, y = math.min(rectangle.x, rectangle.lastX), math.min(rectangle.y, rectangle.lastY)
        local wide, tall = math.abs(rectangle.lastX - rectangle.x), math.abs(rectangle.lastY - rectangle.y)
        ui.Rect(x, y, wide, tall, RECTANGLE_FILL)
        ui.DashedRect(x, y, wide, tall, BOUNDS_COLOR, ui.HasMotion() and RealTime() * ScreenScale(5) or 0, self:GetWide(), self:GetTall())
    end

    self:DrawCursorOverlay(w, h)
    self:DrawAxisMark(h)
    self.activeFraction = ui.Damp(self.activeFraction, EDITOR.activeViewport == self and 1 or 0, 14)
    marauth.render().Rect(0, 0, w, h):Outline(1):Color(VIEW_BORDER.r, VIEW_BORDER.g, VIEW_BORDER.b, 255):Draw()

    if ( self.activeFraction > 0.02 ) then
        marauth.render().Rect(0, 0, w, h):Outline(1):Color(VIEW_ACTIVE.r, VIEW_ACTIVE.g, VIEW_ACTIVE.b, 255 * self.activeFraction):Draw()
    end

    if ( self.kind != "perspective" and EDITOR:IsTypeVisible("map") and EDITOR.reference and (EDITOR.reference.error or !EDITOR.reference.bReady) ) then
        draw.SimpleText(marauth.language:Translate(EDITOR.reference.error or marauth.language:Get("builder.panel.reference.loading")), "marauth.builder.editor.key", w - ScreenScale(3), h - ScreenScale(3), VIEW_MUTED, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end

    self:DrawReveal(w, h)
end

--- Samples the captured cursor once per frame before any viewport paints its local draft.
function EDITOR:SampleActivePreview()
    local viewport = self.activeViewport
    local draft = self.draft
    if ( !self:IsActive() or !draft or !IsValid(viewport) or !viewport:IsVisible() or !viewport.gesture ) then
        return
    end

    local frame = FrameNumber()
    if ( self.previewSampleFrame == frame and self.previewSampleDraft == draft ) then
        return
    end

    self.previewSampleFrame, self.previewSampleDraft = frame, draft
    viewport:UpdateGesture(viewport:CursorPos())
end

vgui.Register("marauth.builder.editor.viewport", PANEL, "EditablePanel")

--- Queues a short-lived flourish over a world box in every view.
---@param kind string `commit`, `delete`, `reject` or `place`.
---@param mins Vector
---@param maxs Vector
---@param color Color
function EDITOR:AddEffect(kind, mins, maxs, color)
    if ( !ui.HasMotion() or !mins ) then
        return
    end

    self.effects = self.effects or {}
    self.effects[#self.effects + 1] = { kind = kind, mins = mins, maxs = maxs, color = color, startedAt = RealTime() }
end

--- Acknowledges a finished server operation with a flourish over what it touched, and a quiet cue.
---@param pending table
---@param bSuccess boolean
function EDITOR:PlayOperationEffect(pending, bSuccess)
    if ( !bSuccess ) then
        self:AddEffect("reject", pending.mins, pending.maxs, ui.colors.failure)
        ui.Cue(MARAUTH_SOUNDS_UI_BACK)
        return
    end

    local bDelete = pending.action == "delete"
    self:AddEffect(bDelete and "delete" or "commit", pending.mins, pending.maxs, bDelete and ui.colors.failure or ui.colors.success)
    ui.Cue(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Retires finished flourishes and advances the camera's framing move.
function EDITOR:ThinkEffects()
    local effects = self.effects

    for index = #(effects or {}), 1, -1 do
        if ( ui.Progress(effects[index].startedAt, EFFECT_TIMES[effects[index].kind]) >= 1 ) then
            table.remove(effects, index)
        end
    end

    local flight = self.cameraFlight

    if ( flight ) then
        local fraction = ui.Ease(ui.Progress(flight.startedAt, FLIGHT_TIME))
        self.camera.pos = LerpVector(fraction, flight.from, flight.to)

        if ( fraction >= 1 ) then
            self.cameraFlight = nil
        end
    end
end

--- Starts flying the 3D camera to a position, which any manual navigation cancels.
---@param position Vector
function EDITOR:FlyCameraTo(position)
    self.cameraFlight = { from = Vector(self.camera.pos), to = position, startedAt = RealTime() }
end

--- Glides every 2D view to a shared focus and magnification.
---@param focus Vector
---@param zoom number
function EDITOR:FlyViewsTo(focus, zoom)
    local views = {}

    for _, viewport in pairs(self.viewports or {}) do
        views[#views + 1] = { viewport = viewport, center = viewport:GetCenter(), zoom = viewport:GetZoom() }
    end

    self.focus = focus
    self.zoom = zoom

    for _, view in ipairs(views) do
        local viewport = view.viewport
        viewport.pan = view.center - focus
        viewport.zoom = view.zoom
        viewport.zoomGoal = nil
        viewport.flight = { pan = viewport.pan, zoom = view.zoom, startedAt = RealTime() }
    end
end

--- Draws local ghost models only inside the editor's own perspective world pass.
function EDITOR:DrawGhosts(bDepth, bSky)
    if ( bDepth or bSky or !self.renderingView ) then
        return
    end

    for _, ghost in ipairs(self.ghosts or {}) do
        if ( IsValid(ghost.entity) and !ghost.bHidden ) then
            if ( ghost.bBonesDirty and isfunction(ghost.entity.SetupBones) ) then
                ghost.entity:SetupBones()
                ghost.bBonesDirty = false
            end

            if ( ghost.Draw ) then
                ghost.Draw(ghost.entity)
            else
                ghost.entity:DrawModel()
            end
        end
    end

    for _, record in ipairs(self.draft and self.draft.records or {}) do
        local geometry = self:GetPreviewGeometry(record)
        if ( !geometry or geometry.bDrawBarrier == false or !istable(geometry.corners) or #geometry.corners != 4 ) then
            continue
        end

        local corners = {}
        for index, point in ipairs(geometry.corners) do
            corners[index] = LocalToWorld(point, angle_zero, record.pos, record.ang or angle_zero)
        end

        render.SetColorMaterial()
        local color = ColorAlpha(geometry.bValid == false and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_INFO, 65)
        render.DrawQuad(corners[1], corners[2], corners[3], corners[4], color)
        render.DrawQuad(corners[4], corners[3], corners[2], corners[1], color)
    end
end

--- Draws bounded authored geometry inside the editor camera's native world pass, unless the scene is fullbright, which would turn every outline white. `DrawFullbrightBounds` covers that case.
function EDITOR:DrawPerspectiveBounds(bDepth, bSky)
    if ( bDepth or bSky or !self.renderingView or self:IsCameraFullbright() ) then
        return
    end

    self:DrawBoundsPass()
end

--- Draws the outlines over a finished fullbright scene with lighting back on, so they keep their colours.
---@param fov number
---@param width number
---@param height number
function EDITOR:DrawFullbrightBounds(fov, width, height)
    render.SetLightingMode(0)
    cam.Start3D(self.camera.pos, self.camera.ang, fov, 0, 0, width, height)
    self:DrawBoundsPass()
    cam.End3D()
end

--- Draws every visible authored outline and the local preview into the current 3D view.
function EDITOR:DrawBoundsPass()
    local viewport = self.perspectiveViewport

    if ( !IsValid(viewport) or !isfunction(self.ArePerspectiveBoundsVisible) ) then
        return
    end

    local draft = self.draft

    if ( draft and !draft.recordIndex ) then
        self:IndexDraftRecords()
    end

    local draftKeys = draft and draft.recordIndex or {}
    local camera = self.camera.pos
    local objectCount, zoneCount = 0, 0

    for _, record in ipairs(self:GetVisibleRecords()) do
        local key = self:Key(record.collection, record.id)

        if ( draftKeys[key] or !self:ArePerspectiveBoundsVisible(record) ) then
            continue
        end

        local bSelected = self.selection and self.selection[key] != nil

        if ( !bSelected ) then
            local bZone = record.collection == "zones"

            if ( (bZone and zoneCount >= PERSPECTIVE_ZONE_BOUNDS_LIMIT) or (!bZone and objectCount >= PERSPECTIVE_OBJECT_BOUNDS_LIMIT) ) then
                continue
            end

            local mins, maxs = self:GetWorldBounds(record)
            local x = math.max(mins.x - camera.x, 0, camera.x - maxs.x)
            local y = math.max(mins.y - camera.y, 0, camera.y - maxs.y)
            local z = math.max(mins.z - camera.z, 0, camera.z - maxs.z)

            if ( x * x + y * y + z * z > PERSPECTIVE_BOUNDS_DISTANCE_SQR ) then
                continue
            end

            if ( bZone ) then
                zoneCount = zoneCount + 1
            else
                objectCount = objectCount + 1
            end
        end

        local mins, maxs = self:GetBounds(record)

        if ( bSelected ) then
            render.SetColorMaterial()
            render.DrawBox(record.pos, record.ang or angle_zero, mins, maxs, SELECTED_FILL)
        end

        render.DrawWireframeBox(record.pos, record.ang or angle_zero, mins, maxs, viewport:GetRecordColor(record, bSelected == true), false)
    end

    for _, record in ipairs(draft and draft.records or {}) do
        if ( self:ArePerspectiveBoundsVisible(record) ) then
            local mins, maxs = self:GetBounds(record)
            render.DrawWireframeBox(record.pos, record.ang or angle_zero, mins, maxs, PREVIEW_COLOR, false)
        end
    end
end

--- Advances map-reference preparation once each visible editor frame.
function EDITOR:ThinkReference()
    if ( !self:IsActive() or !self:IsTypeVisible("map") ) then
        return
    end

    self:BeginReference()
    self:BuildReference()
end

--- Reuses one camera texture across splitter changes, allocating only for screen resolution changes.
function EDITOR:EnsureCameraTarget()
    local width, height = ScrW(), ScrH()
    local size = width .. "x" .. height
    if ( self.cameraTarget and self.cameraTargetSize == size and self.cameraFormat == 2 ) then
        return
    end

    self.cameraTargetSize = size
    self.cameraFormat = 2
    self.cameraTarget = GetRenderTargetEx("marauth_builder_editor_camera_" .. size, width, height, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_SEPARATE, TARGET_FLAGS, 0, IMAGE_FORMAT_RGBA8888)
    self.cameraMaterial = CreateMaterial("marauth_builder_editor_camera_material_neutral_" .. size, "UnlitGeneric", {
        ["$basetexture"] = self.cameraTarget:GetName(),
        ["$ignorez"] = "1",
        ["$nofog"] = "1",
        ["$vertexcolor"] = "0",
        ["$vertexalpha"] = "0",
        ["$color"] = "[1 1 1]",
        ["$alpha"] = "1",
    })
    self.bCameraReady = false
end

--- Temporarily hides filtered entities and model sources replaced by a local authored preview.
---@param hidden table
function EDITOR:PrepareCameraVisibility(hidden)
    local replacements = {}
    local draft = self.draft

    if ( draft and (draft.action == "transform" or draft.action == "update" or draft.action == "align") ) then
        for _, ghost in ipairs(self.ghosts or {}) do
            local original = draft.originals and draft.originals[ghost.index]
            local preview = draft.records and draft.records[ghost.index]

            if ( IsValid(ghost.entity) and original and preview and original.collection == "placements" and isstring(original.class) and original.class != "" and isstring(preview.model) and preview.model != "" and original.id == preview.id ) then
                replacements[self:Key(original.collection, original.id)] = original.class
            end
        end
    end

    for _, record in ipairs(self:GetRecords()) do
        if ( record.collection != "placements" ) then
            continue
        end

        local replacementClass = replacements[self:Key(record.collection, record.id)]
        local bReplacement = replacementClass != nil and replacementClass == record.class

        if ( self:IsRecordVisible(record) and !bReplacement ) then
            continue
        end

        local entity = Entity(tonumber(record.entity) or -1)

        if ( !IsValid(entity) or entity:GetNW2String("builder.id", "") != record.id ) then
            continue
        end

        if ( bReplacement and (!isfunction(entity.GetClass) or entity:GetClass() != replacementClass) ) then
            continue
        end

        hidden[#hidden + 1] = { entity = entity, bNoDraw = entity:GetNoDraw() }
        entity:SetNoDraw(true)
    end
end

--- Restores entity drawing after a camera scene, including failed render attempts.
---@param hidden table
function EDITOR:RestoreCameraVisibility(hidden)
    for _, state in ipairs(hidden) do
        if ( IsValid(state.entity) ) then
            state.entity:SetNoDraw(state.bNoDraw)
        end
    end
end

--- Renders the editor's single live scene with protected render-target cleanup.
function EDITOR:RenderPerspectiveView()
    local viewport = self.perspectiveViewport
    if ( self.renderingView or !self:IsActive() or !IsValid(viewport) or !viewport:IsVisible() ) then
        return
    end

    local width, height = viewport:GetSize()
    width, height = math.floor(width), math.floor(height)
    if ( width < 1 or height < 1 ) then
        return
    end

    local frameNumber = FrameNumber()
    if ( self.cameraFrame == frameNumber ) then
        return
    end

    self.cameraFrame = frameNumber
    self:EnsureCameraTarget()
    local bPushed = false
    local hidden = {}
    local blend = render.GetBlend()
    local red, green, blue = render.GetColorModulation()
    local bFullbright = self:IsCameraFullbright()
    local fov = self:GetCameraFOV()
    self.renderingView = true

    local bSuccess, reason = pcall(function()
        render.PushRenderTarget(self.cameraTarget, 0, 0, width, height)
        bPushed = true
        render.Clear(0, 0, 0, 255, true, true)
        render.SetBlend(1)
        render.SetColorModulation(1, 1, 1)
        self:PrepareCameraVisibility(hidden)

        if ( bFullbright ) then
            render.SetLightingMode(1)
        end

        render.RenderView({
            origin = self.camera.pos,
            angles = self.camera.ang,
            x = 0,
            y = 0,
            w = width,
            h = height,
            aspect = width / height,
            fov = fov,
            drawhud = false,
            drawviewmodel = false,
            drawmonitors = false,
            dopostprocess = false,
        })

        if ( bFullbright ) then
            self:DrawFullbrightBounds(fov, width, height)
        end
    end)

    if ( bFullbright ) then
        render.SetLightingMode(0)
    end

    if ( bPushed ) then
        render.PopRenderTarget()
    end

    self:RestoreCameraVisibility(hidden)
    render.SetBlend(blend)
    render.SetColorModulation(red, green, blue)
    self.renderingView = false

    if ( bSuccess ) then
        self.cameraWidth = width
        self.cameraHeight = height
        self.bCameraReady = true
    elseif ( (self.nextRenderError or 0) < RealTime() ) then
        self.nextRenderError = RealTime() + 10
        marauth.util:PrintError("[Build Editor] Camera render failed: " .. tostring(reason))
    end
end

hook.Add("Think", "marauth.builder.editor.reference", function()
    EDITOR:ThinkReference()
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.builder.editor.ghosts", function(bDepth, bSky)
    EDITOR:DrawGhosts(bDepth, bSky)
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.builder.editor.bounds", function(bDepth, bSky)
    EDITOR:DrawPerspectiveBounds(bDepth, bSky)
end)

hook.Remove("PreDrawHUD", "marauth.builder.editor.camera.render")

hook.Add("PreDrawViewModel", "marauth.builder.editor.camera.viewmodel", function()
    if ( EDITOR:IsActive() ) then
        return true
    end
end)

hook.Add("PreDrawPlayerHands", "marauth.builder.editor.camera.hands", function()
    if ( EDITOR:IsActive() ) then
        return true
    end
end)

hook.Add("RenderScene", "marauth.builder.editor.camera.render", function()
    if ( EDITOR.renderingView or !EDITOR:IsActive() ) then
        return
    end

    EDITOR:SampleActivePreview()
    EDITOR:RenderPerspectiveView()
    render.Clear(30, 32, 34, 255, true, true)

    return true
end)
