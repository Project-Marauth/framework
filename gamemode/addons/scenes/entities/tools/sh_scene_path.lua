--- Scene authoring tool: derive a moving scene from two timed snapshots. Workflow: 1. Aim where the camera should start, left-click. The tool stores the `start` frame (pos1, ang1) and the timestamp. 2. Fly to where the camera should be at the end of the scene, left-click again. The tool stores the `end` frame (pos2, ang2) and inverts the runtime accumulation: dir      = (pos2 - pos1) / (POSITION_RATE * duration) angleDir = (ang2 - ang1) / (ANGLE_RATE    * duration) where `duration` is the configured scene length (default 5s, matching `MARAUTH_SCENES_DURATION` in `client/hooks.lua`). Yaw uses `math.AngleDifference` so wraparound picks the short path. Right-click resets the `end` frame only (keeps `start`). Reload cancels.

TOOL.Category   = "Marauth"
TOOL.Name       = "#tool.scene_path.name"
TOOL.Command    = nil
TOOL.ConfigName = ""

TOOL.ClientConVar = {
    duration = "5",
    fov      = "45",
}

if ( CLIENT ) then
    marauth.language:AddEngine("tool.scene_path.name", "scenes.tool.scene_path.name")
    marauth.language:AddEngine("tool.scene_path.desc", "scenes.tool.scene_path.desc")
    marauth.language:AddEngine("tool.scene_path.0", "scenes.tool.scene_path.0")
    marauth.language:AddEngine("tool.scene_path.1", "scenes.tool.scene_path.1")
    marauth.language:AddEngine("tool.scene_path.left", "scenes.tool.scene_path.left")
    marauth.language:AddEngine("tool.scene_path.right", "scenes.tool.scene_path.right")
    marauth.language:AddEngine("tool.scene_path.reload", "scenes.tool.scene_path.reload")

    TOOL.Information = {
        { name = "0",      stage = 0 },
        { name = "1",      stage = 1 },
        { name = "left" },
        { name = "right" },
        { name = "reload" },
    }
end

local COLOR_START = Color(80, 220, 120, 220)
local COLOR_END   = Color(255, 110, 110, 220)
local COLOR_LIVE  = Color(80, 200, 255, 220)
local COLOR_PATH  = Color(255, 200,  80, 220)

local function getPositionRate()
    return MARAUTH_SCENES_POSITION_RATE or 35
end

local function getAngleRate()
    return MARAUTH_SCENES_ANGLE_RATE or 1
end

local function formatVector(vec)
    return string.format("Vector(%d, %d, %d)",
        math.Round(vec.x), math.Round(vec.y), math.Round(vec.z))
end

local function formatAngle(ang)
    return string.format("Angle(%d, %d, %d)",
        math.Round(ang.p), math.Round(ang.y), math.Round(ang.r))
end

local function formatVectorFloat(vec)
    return string.format("Vector(%.3f, %.3f, %.3f)", vec.x, vec.y, vec.z)
end

local function formatAngleFloat(ang)
    return string.format("Angle(%.3f, %.3f, %.3f)", ang.p, ang.y, ang.r)
end

--- Derive `dir` / `angleDir` from two endpoints over `duration` seconds. Mirrors the runtime integration in `client/hooks.lua`.
---@realm shared
---@param pos1 Vector Start position.
---@param ang1 Angle Start angle.
---@param pos2 Vector End position.
---@param ang2 Angle End angle.
---@param duration number Scene length in seconds.
---@return Vector dir Per-tick position rate.
---@return Angle angleDir Per-tick angle rate.
local function derivePath(pos1, ang1, pos2, ang2, duration)
    local posScale = getPositionRate() * duration
    local angScale = getAngleRate()    * duration
    if ( posScale <= 0 ) then posScale = 1 end
    if ( angScale <= 0 ) then angScale = 1 end

    local dir = (pos2 - pos1) / posScale

    local angleDir = Angle(
        math.AngleDifference(ang2.p, ang1.p) / angScale,
        math.AngleDifference(ang2.y, ang1.y) / angScale,
        math.AngleDifference(ang2.r, ang1.r) / angScale
    )

    return dir, angleDir
end

local function buildSnippet(start, finish, duration, fov)
    local dir, angleDir = derivePath(start.pos, start.ang, finish.pos, finish.ang, duration)

    return string.format(
        "-- captured over %.2fs\n" ..
        "{\n" ..
        "    pos      = %s,\n" ..
        "    ang      = %s,\n" ..
        "    dir      = %s,\n" ..
        "    angleDir = %s,\n" ..
        "    fov      = %d,\n" ..
        "},",
        duration,
        formatVector(start.pos),
        formatAngle(start.ang),
        formatVectorFloat(dir),
        formatAngleFloat(angleDir),
        fov)
end

local function captureFrame(client)
    return {
        pos = client:EyePos(),
        ang = client:EyeAngles(),
    }
end

--- Returns the current capture stage (0 = awaiting start frame, 1 = awaiting end frame).
---@realm shared
---@return number stage The current capture stage.
function TOOL:GetStage()
    if ( self.startFrame ) then return 1 end

    return 0
end

--- Captures the start frame, or on the second click finalises and copies the derived path snippet.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:LeftClick(trace)
    if ( SERVER ) then return true end

    local client = self:GetOwner()
    if ( !IsValid(client) ) then return false end

    local duration = math.max(0.1, self:GetClientNumber("duration", 5))
    local fov      = math.Clamp(self:GetClientNumber("fov", 45), 1, 179)

    if ( !self.startFrame ) then
        self.startFrame = captureFrame(client)
        marauth.client:Notify(marauth.language:Get("scenes.path.notify.start"), MARAUTH_TYPE_NOTICE)
        return true
    end

    local finish = captureFrame(client)
    local snippet = buildSnippet(self.startFrame, finish, duration, fov)
    SetClipboardText(snippet)

    marauth.client:Notify(marauth.language:Get("scenes.path.notify.copied", duration, fov), MARAUTH_TYPE_TIP)
    MsgC(Color(120, 200, 255), "[Scene Path] ", color_white, snippet .. "\n")

    self.startFrame = nil

    return true
end

--- Resamples the end frame from the current view and copies the snippet, keeping the start frame for further iteration.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:RightClick(trace)
    if ( SERVER ) then return true end

    local client = self:GetOwner()
    if ( !IsValid(client) ) then return false end

    if ( !self.startFrame ) then
        marauth.client:Notify(marauth.language:Get("scenes.path.notify.none"), MARAUTH_TYPE_ALERT)
        return false
    end

    local duration = math.max(0.1, self:GetClientNumber("duration", 5))
    local fov      = math.Clamp(self:GetClientNumber("fov", 45), 1, 179)
    local finish   = captureFrame(client)
    local snippet  = buildSnippet(self.startFrame, finish, duration, fov)

    SetClipboardText(snippet)
    marauth.client:Notify(marauth.language:Get("scenes.path.notify.resampled"), MARAUTH_TYPE_NOTICE)
    MsgC(Color(120, 200, 255), "[Scene Path] ", color_white, snippet .. "\n")

    return true
end

--- Cancels any pending start frame.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the reload was handled.
function TOOL:Reload(trace)
    if ( SERVER ) then return true end

    if ( !self.startFrame ) then
        return false
    end

    self.startFrame = nil
    marauth.client:Notify(marauth.language:Get("scenes.path.notify.cleared"), MARAUTH_TYPE_NOTICE)

    return true
end

--- Clears the pending start frame when the tool is holstered.
---@realm shared
function TOOL:Holster()
    self.startFrame = nil
end

--- Clears the pending start frame when the tool is deployed.
---@realm shared
function TOOL:Deploy()
    self.startFrame = nil
end

if ( CLIENT ) then
    --- Draws the live eye marker, the captured start frame, and an integrated preview of the derived path.
    ---@realm client
    function TOOL:DrawPreview()
        local client = self:GetOwner()
        if ( !IsValid(client) ) then return end

        local pos = client:EyePos()
        local ang = client:EyeAngles()

        render.SetColorMaterial()
        render.DrawSphere(pos, 4, 12, 12, COLOR_LIVE)
        render.DrawLine(pos, pos + ang:Forward() * 64, COLOR_LIVE, true)

        if ( !self.startFrame ) then return end

        render.DrawSphere(self.startFrame.pos, 5, 12, 12, COLOR_START)
        render.DrawLine(self.startFrame.pos,
            self.startFrame.pos + self.startFrame.ang:Forward() * 64,
            COLOR_START, true)

        render.DrawSphere(pos, 5, 12, 12, COLOR_END)

        local duration = math.max(0.1, self:GetClientNumber("duration", 5))
        local dir, angleDir = derivePath(self.startFrame.pos, self.startFrame.ang, pos, ang, duration)

        local samples = 16
        local previous = self.startFrame.pos
        local angRate = getAngleRate()
        local posRate = getPositionRate()
        for i = 1, samples do
            local t = i / samples
            local elapsed = t * duration
            local sample = self.startFrame.pos + dir * posRate * elapsed
            render.DrawLine(previous, sample, COLOR_PATH, true)

            local interpAng = Angle(
                self.startFrame.ang.p + angleDir.p * angRate * elapsed,
                self.startFrame.ang.y + angleDir.y * angRate * elapsed,
                self.startFrame.ang.r + angleDir.r * angRate * elapsed
            )
            render.DrawLine(sample, sample + interpAng:Forward() * 24, COLOR_LIVE, true)

            previous = sample
        end
    end

    hook.Add("PostDrawTranslucentRenderables", "marauth.scene_path.preview", function(bDepth, bSky)
        if ( bDepth or bSky ) then return end

        local client = marauth.client
        if ( !IsValid(client) ) then return end

        local wep = client:GetActiveWeapon()
        if ( !IsValid(wep) or wep:GetClass() != "gmod_tool" ) then return end
        if ( wep.GetMode and wep:GetMode() != "scene_path" ) then return end

        local tool = wep.GetToolObject and wep:GetToolObject() or nil
        if ( !tool or !tool.GetOwner ) then return end

        tool:DrawPreview()
    end)
end

--- Builds the tool's context-panel controls (header, duration slider, FOV slider).
---@realm client
---@param cpanel Panel The tool control panel.
function TOOL.BuildCPanel(cpanel)
    cpanel:AddControl("Header", {
        Text        = "#tool.scene_path.name",
        Description = "#tool.scene_path.desc",
    })

    cpanel:AddControl("Slider", {
        Label   = marauth.language:Get("scenes.tool.scene_path.duration"),
        Command = "scene_path_duration",
        Type    = "Float",
        Min     = 0.5,
        Max     = 30,
    })

    cpanel:AddControl("Slider", {
        Label   = marauth.language:Get("scenes.tool.fov"),
        Command = "scene_path_fov",
        Type    = "Integer",
        Min     = 1,
        Max     = 179,
    })
end

TOOL:CreateConVars()
