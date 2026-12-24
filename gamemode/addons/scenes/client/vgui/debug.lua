---@class marauth.scenes.debug
--- Developer HUD and in-world visualizer for the main-menu scenes addon. Registers a `marauth.debug` section listing the active scene and its live progress, plus a `PostDrawTranslucentRenderables` pass that draws each registered scene's deterministic camera trajectory.

if ( !CLIENT ) then return end

marauth.scenes.debug = marauth.scenes.debug or {}

local DEBUG = marauth.scenes.debug

DEBUG.SAMPLE_COUNT     = 16
DEBUG.FRUSTUM_SAMPLES  = 6
DEBUG.FRUSTUM_LENGTH   = 64
DEBUG.LOOK_RAY_LENGTH  = 256
DEBUG.ENDPOINT_RADIUS  = 6
DEBUG.LABEL_OFFSET     = Vector(0, 0, 18)
DEBUG.FRUSTUM_ASPECT   = 16 / 9

local COLOR_START   = MARAUTH_COLOR_SUCCESS
local COLOR_END     = MARAUTH_COLOR_ERROR
local COLOR_PATH    = MARAUTH_COLOR_WARNING
local COLOR_FRUSTUM = MARAUTH_COLOR_WHITE_60
local COLOR_LOOK    = MARAUTH_COLOR_INFO
local COLOR_ACTIVE  = MARAUTH_COLOR_INFO

local function getDuration()
    return MARAUTH_SCENES_DURATION or 5
end

local function getPositionRate()
    return MARAUTH_SCENES_POSITION_RATE or 35
end

local function getAngleRate()
    return MARAUTH_SCENES_ANGLE_RATE or 1
end

local function getDefaultFov()
    return MARAUTH_SCENES_FOV or 45
end

--- Integrate a scene's state at the normalised parameter `t` in [0, 1]. Mirrors the per-frame accumulation in `CalcView` so the previewed pose at `t = 1` matches the runtime endpoint to within float error.
---@realm client
---@param scene table The scene table from `marauth.scenes:GetActiveScene()`.
---@param t number Normalised time, clamped internally.
---@return Vector pos The integrated camera position.
---@return Angle ang The integrated camera angle.
---@return number fov The scene field of view.
function DEBUG:Sample(scene, t)
    t = math.Clamp(t, 0, 1)

    local elapsed  = t * getDuration()
    local pos      = scene.pos or vector_origin
    local ang      = scene.ang or angle_zero
    local dir      = scene.dir or vector_origin
    local angleDir = scene.angleDir or angle_zero
    local fov      = scene.fov or getDefaultFov()

    local samplePos = pos + dir * getPositionRate() * elapsed

    local angleStep = getAngleRate() * elapsed
    local sampleAng = Angle(
        ang.p + angleDir.p * angleStep,
        ang.y + angleDir.y * angleStep,
        ang.r + angleDir.r * angleStep
    )

    return samplePos, sampleAng, fov
end

local function drawFrustum(pos, ang, fov, length, color)
    local forward = ang:Forward()
    local right   = ang:Right()
    local up      = ang:Up()

    local halfFov = math.rad(fov * 0.5)
    local far     = pos + forward * length
    local h       = math.tan(halfFov) * length
    local w       = h * DEBUG.FRUSTUM_ASPECT

    local tl = far + up * h - right * w
    local tr = far + up * h + right * w
    local bl = far - up * h - right * w
    local br = far - up * h + right * w

    render.DrawLine(pos, tl, color, true)
    render.DrawLine(pos, tr, color, true)
    render.DrawLine(pos, bl, color, true)
    render.DrawLine(pos, br, color, true)
    render.DrawLine(tl, tr, color, true)
    render.DrawLine(tr, br, color, true)
    render.DrawLine(br, bl, color, true)
    render.DrawLine(bl, tl, color, true)
end

local function drawPath(scene, color)
    local previous = select(1, DEBUG:Sample(scene, 0))
    for i = 1, DEBUG.SAMPLE_COUNT do
        local t = i / DEBUG.SAMPLE_COUNT
        local pos = DEBUG:Sample(scene, t)
        render.DrawLine(previous, pos, color, true)
        previous = pos
    end
end

local function drawLookArc(scene)
    local prev

    for i = 0, DEBUG.SAMPLE_COUNT do
        local t = i / DEBUG.SAMPLE_COUNT
        local pos, ang = DEBUG:Sample(scene, t)
        local hit = pos + ang:Forward() * DEBUG.LOOK_RAY_LENGTH
        if ( prev ) then
            render.DrawLine(prev, hit, COLOR_LOOK, true)
        end

        prev = hit
    end
end

local function drawFrustumSamples(scene, color)
    for i = 0, DEBUG.FRUSTUM_SAMPLES do
        local t = i / DEBUG.FRUSTUM_SAMPLES
        local pos, ang, fov = DEBUG:Sample(scene, t)
        drawFrustum(pos, ang, fov, DEBUG.FRUSTUM_LENGTH, color)
    end
end

--- Draw a single scene's trajectory.
---@realm client
---@param index number Scene index (1-based).
---@param scene table Scene definition.
---@param bActive boolean Whether this scene is currently playing.
function DEBUG:DrawScene(index, scene, bActive)
    if ( !istable(scene) ) then return end

    local startPos = self:Sample(scene, 0)
    local endPos   = self:Sample(scene, 1)

    local pathColor    = bActive and COLOR_ACTIVE or COLOR_PATH
    local frustumColor = bActive and COLOR_ACTIVE or COLOR_FRUSTUM

    render.SetColorMaterial()
    render.DrawSphere(startPos, self.ENDPOINT_RADIUS, 12, 12, COLOR_START)
    render.DrawSphere(endPos,   self.ENDPOINT_RADIUS, 12, 12, COLOR_END)

    drawPath(scene, pathColor)
    drawFrustumSamples(scene, frustumColor)
    drawLookArc(scene)

    if ( bActive ) then
        local runtime = marauth.scenes.runtime
        local startedAt = runtime and runtime.startedAt or 0
        local elapsed = math.Clamp(CurTime() - startedAt, 0, getDuration())
        local t = elapsed / getDuration()
        local livePos, liveAng, liveFov = self:Sample(scene, t)
        render.DrawSphere(livePos, self.ENDPOINT_RADIUS * 0.75, 12, 12, COLOR_ACTIVE)
        drawFrustum(livePos, liveAng, liveFov, self.FRUSTUM_LENGTH * 1.5, COLOR_ACTIVE)
    end
end

local function drawSceneLabel(index, scene, bActive)
    if ( !istable(scene) or !isvector(scene.pos) ) then return end

    local screen = (scene.pos + DEBUG.LABEL_OFFSET):ToScreen()
    if ( !screen.visible ) then return end

    local color = bActive and COLOR_ACTIVE or MARAUTH_COLOR_WHITE
    local pos   = scene.pos
    local ang   = scene.ang or angle_zero
    local dir   = scene.dir or vector_origin
    local angDir = scene.angleDir or angle_zero
    local fov   = scene.fov or getDefaultFov()

    draw.SimpleText("scene " .. index, "DermaDefaultBold", screen.x, screen.y - 28, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("pos %.0f %.0f %.0f", pos.x, pos.y, pos.z),
        "DermaDefault", screen.x, screen.y - 14, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("ang %.0f %.0f %.0f", ang.p, ang.y, ang.r),
        "DermaDefault", screen.x, screen.y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("dir %.1f %.1f %.1f", dir.x, dir.y, dir.z),
        "DermaDefault", screen.x, screen.y + 14, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("angDir %.1f %.1f %.1f  fov %d", angDir.p, angDir.y, angDir.r, fov),
        "DermaDefault", screen.x, screen.y + 28, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function getScenes()
    local scenes = marauth.scenes:GetActiveScene()
    return istable(scenes) and scenes or nil
end

local function getActiveIndex()
    local runtime = marauth.scenes.runtime
    if ( !istable(runtime) ) then return nil end
    if ( !runtime.endsAt or runtime.endsAt < CurTime() ) then return nil end
    if ( !IsValid(marauth.ui.main) or !marauth.ui.main:IsVisible() ) then return nil end

    return runtime.id
end

local function formatVector(vec)
    if ( !isvector(vec) ) then return "<none>" end

    return string.format("%.0f  %.0f  %.0f", vec.x, vec.y, vec.z)
end

local function formatAngle(ang)
    if ( !isangle(ang) ) then return "<none>" end

    return string.format("%.0f  %.0f  %.0f", ang.p, ang.y, ang.r)
end

marauth.debug:RegisterSection("scenes", {
    title  = "Scenes",
    order  = 50,
    anchor = "bottom",
    rows   = function(section)
        local scenes    = getScenes()
        local activeIdx = getActiveIndex()
        local rows = {
            { "map",   game.GetMap() },
            { "count", scenes and tostring(#scenes) or "<none>" },
            { "active", activeIdx and tostring(activeIdx) or "<idle>" },
        }

        local runtime = marauth.scenes.runtime
        if ( activeIdx and istable(runtime) and scenes ) then
            local elapsed  = math.max(0, CurTime() - (runtime.startedAt or 0))
            local duration = getDuration()
            local t        = math.Clamp(elapsed / duration, 0, 1)
            local scene    = scenes[activeIdx]

            rows[#rows + 1] = { "elapsed",
                string.format("%.2fs / %ds  (%.0f%%)", elapsed, duration, t * 100) }

            if ( istable(scene) ) then
                local pos, ang, fov = DEBUG:Sample(scene, t)
                rows[#rows + 1] = { "camera pos", formatVector(pos) }
                rows[#rows + 1] = { "camera ang", formatAngle(ang) }
                rows[#rows + 1] = { "camera fov", tostring(fov) }
            end
        end

        return rows
    end,
})

hook.Add("PostDrawTranslucentRenderables", "marauth.scenes.debug", function(_, skybox)
    if ( skybox or !marauth.util:GetDeveloperMode() ) then return end
    if ( !marauth.option:Get("debug.scenes", true) ) then return end

    local scenes = getScenes()
    if ( !scenes ) then return end

    local activeIdx = getActiveIndex()

    cam.IgnoreZ(true)

        for i = 1, #scenes do
            DEBUG:DrawScene(i, scenes[i], i == activeIdx)
        end

    cam.IgnoreZ(false)

    cam.Start2D()

        for i = 1, #scenes do
            drawSceneLabel(i, scenes[i], i == activeIdx)
        end

    cam.End2D()
end)
