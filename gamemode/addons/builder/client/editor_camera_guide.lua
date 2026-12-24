local EDITOR = marauth.builder.editor

local GUIDE_COLOR = Color(255, 35, 30)
local GUIDE_DEPTH = 512
local DEFAULT_FOV = 75
local MINIMUM_FOV = 20
local MAXIMUM_FOV = 120
local CORNERS = {
    { x = 0, y = 0 },
    { x = 1, y = 0 },
    { x = 1, y = 1 },
    { x = 0, y = 1 },
}

EDITOR.cameraFOVs = { 50, 60, 75, 90, 100, 110 }

marauth.option:Add("builder.editorShowCameraGuide", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.shared.category.build_mode",
    name = "@builder.client.option.camera_guide",
})

marauth.option:Add("builder.editorCameraFOV", "number", DEFAULT_FOV, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.shared.category.build_mode",
    name = "@builder.client.option.camera_fov",
    min = MINIMUM_FOV,
    max = MAXIMUM_FOV,
    step = 1,
    decimals = 0,
})

marauth.option:Add("builder.editorCameraFullbright", "boolean", false, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.shared.category.build_mode",
    name = "@builder.client.option.fullbright",
})

--- Returns whether the 3D camera ignores the map's lighting.
---@return boolean
function EDITOR:IsCameraFullbright()
    return marauth.option:Get("builder.editorCameraFullbright", false) == true
end

--- Changes only how the 3D camera draws, so the game view and saved objects keep their lighting.
---@param bFullbright boolean
function EDITOR:SetCameraFullbright(bFullbright)
    marauth.option:Set("builder.editorCameraFullbright", bFullbright == true)
end

--- Returns the personal field of view shared by the 3D camera's render, its picking and its guide.
---@return number
function EDITOR:GetCameraFOV()
    return math.Clamp(tonumber(marauth.option:Get("builder.editorCameraFOV", DEFAULT_FOV)) or DEFAULT_FOV, MINIMUM_FOV, MAXIMUM_FOV)
end

--- Changes the 3D camera's personal field of view, leaving saved objects alone.
---@param fov number
function EDITOR:SetCameraFOV(fov)
    fov = math.Clamp(math.Round(fov), MINIMUM_FOV, MAXIMUM_FOV)
    marauth.option:Set("builder.editorCameraFOV", fov)

    if ( self.SetStatus ) then
        self:SetStatus(marauth.language:Get("builder.client.camera_fov_set", fov))
    end
end

--- Returns whether the perspective camera marker and viewing pyramid are visible in orthographic views.
---@return boolean
function EDITOR:IsCameraGuideVisible()
    return marauth.option:Get("builder.editorShowCameraGuide", true) != false
end

--- Changes only the local orthographic camera guide visibility.
---@param bVisible boolean
function EDITOR:SetCameraGuideVisible(bVisible)
    marauth.option:Set("builder.editorShowCameraGuide", bVisible == true)
end

--- Reuses one physical viewing pyramid while the camera transform and perspective aspect remain unchanged.
---@param editor table
---@return table|nil
local function GetGuidePoints(editor)
    local camera = editor.camera

    if ( !camera or !isvector(camera.pos) or !isangle(camera.ang) ) then
        return
    end

    local width, height = 640, 480
    local perspective = editor.perspectiveViewport

    if ( IsValid(perspective) ) then
        local perspectiveWide, perspectiveTall = perspective:GetSize()

        if ( perspectiveWide > 0 and perspectiveTall > 0 ) then
            width, height = perspectiveWide, perspectiveTall
        end
    end

    local position, angles = camera.pos, camera.ang
    local fov = editor:GetCameraFOV()
    local cache = editor.cameraGuideCache

    if ( cache and cache.x == position.x and cache.y == position.y and cache.z == position.z and cache.pitch == angles.p and cache.yaw == angles.y and cache.roll == angles.r and cache.width == width and cache.height == height and cache.fov == fov ) then
        return cache.points
    end

    local origin = Vector(position.x, position.y, position.z)
    local forward = angles:Forward()
    local points = { origin }

    for _, corner in ipairs(CORNERS) do
        local direction = util.AimVector(angles, fov, corner.x * width, corner.y * height, width, height)
        local depth = direction:Dot(forward)

        if ( depth <= 0 ) then
            return
        end

        points[#points + 1] = origin + direction * (GUIDE_DEPTH / depth)
    end

    points[6] = origin + forward * GUIDE_DEPTH
    editor.cameraGuideCache = {
        x = position.x,
        y = position.y,
        z = position.z,
        pitch = angles.p,
        yaw = angles.y,
        roll = angles.r,
        width = width,
        height = height,
        fov = fov,
        points = points,
    }

    return points
end

--- Projects the perspective camera's physical viewing pyramid into one orthographic viewport.
---@param viewport Panel
---@param w number
---@param h number
function EDITOR:DrawCameraGuide(viewport, w, h)
    if ( !self:IsCameraGuideVisible() or !IsValid(viewport) or viewport.kind == "perspective" or w < 1 or h < 1 ) then
        return
    end

    local points = GetGuidePoints(self)

    if ( !points ) then
        return
    end

    local projected = {}
    local projection = isfunction(viewport.GetOrthoProjection) and viewport:GetOrthoProjection(w, h)

    for index, point in ipairs(points) do
        if ( projection ) then
            projected[index] = {
                x = projection.offsetX + point[projection.u] * projection.scale,
                y = projection.offsetY - point[projection.v] * projection.scale,
            }
        elseif ( isfunction(viewport.Project) ) then
            projected[index] = viewport:Project(point)
        end

        if ( !projected[index] ) then
            return
        end
    end

    local origin = projected[1]
    surface.SetDrawColor(GUIDE_COLOR)

    for index = 2, 5 do
        local corner = projected[index]
        local nextCorner = projected[index == 5 and 2 or index + 1]
        surface.DrawLine(origin.x, origin.y, corner.x, corner.y)
        surface.DrawLine(corner.x, corner.y, nextCorner.x, nextCorner.y)
    end

    local center = projected[6]
    surface.DrawLine(origin.x, origin.y, center.x, center.y)

    if ( origin.x >= 0 and origin.x <= w and origin.y >= 0 and origin.y <= h ) then
        marauth.render.Draw(0, origin.x - 3, origin.y - 3, 6, 6, GUIDE_COLOR)
        marauth.render.DrawOutlined(0, origin.x - 5, origin.y - 5, 10, 10, GUIDE_COLOR, 1)
        draw.SimpleText(marauth.language:Get("builder.client.camera_guide_label"), "marauth.builder.editor.caption", origin.x + 9, origin.y - 7, GUIDE_COLOR, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end
end
