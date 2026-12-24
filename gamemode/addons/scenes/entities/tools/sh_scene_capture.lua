--- Scene authoring tool: capture a static starting frame. Left-click captures the player's current eye pos/ang and the configured FOV, copies a single-frame `marauth.scenes` snippet to the clipboard, and prints it to console. Right-click cycles the captured FOV through a few common presets. Reload reprints the last capture without overwriting the clipboard.

TOOL.Category   = "Marauth"
TOOL.Name       = "#tool.scene_capture.name"
TOOL.Command    = nil
TOOL.ConfigName = ""

TOOL.ClientConVar = {
    fov = "45",
}

if ( CLIENT ) then
    marauth.language:AddEngine("tool.scene_capture.name", "scenes.tool.scene_capture.name")
    marauth.language:AddEngine("tool.scene_capture.desc", "scenes.tool.scene_capture.desc")
    marauth.language:AddEngine("tool.scene_capture.left", "scenes.tool.scene_capture.left")
    marauth.language:AddEngine("tool.scene_capture.right", "scenes.tool.scene_capture.right")
    marauth.language:AddEngine("tool.scene_capture.reload", "scenes.tool.scene_capture.reload")

    TOOL.Information = {
        { name = "left" },
        { name = "right" },
        { name = "reload" },
    }
end

local FOV_PRESETS = { 45, 60, 75, 90 }

local COLOR_LIVE     = Color(80, 200, 255, 220)
local COLOR_CAPTURED = Color(255, 200,  80, 220)

local function formatVector(vec)
    return string.format("Vector(%d, %d, %d)",
        math.Round(vec.x), math.Round(vec.y), math.Round(vec.z))
end

local function formatAngle(ang)
    return string.format("Angle(%d, %d, %d)",
        math.Round(ang.p), math.Round(ang.y), math.Round(ang.r))
end

local function buildSnippet(pos, ang, fov)
    return string.format(
        "{\n" ..
        "    pos      = %s,\n" ..
        "    ang      = %s,\n" ..
        "    dir      = Vector(0, 0, 0),\n" ..
        "    angleDir = Angle(0, 0, 0),\n" ..
        "    fov      = %d,\n" ..
        "},",
        formatVector(pos), formatAngle(ang), fov)
end

--- Captures the owner's current eye pos/ang and FOV, copies the `marauth.scenes` frame snippet to the clipboard and prints it.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:LeftClick(trace)
    if ( SERVER ) then return true end

    local client = self:GetOwner()
    if ( !IsValid(client) ) then return false end

    local pos = client:EyePos()
    local ang = client:EyeAngles()
    local fov = math.Clamp(self:GetClientNumber("fov", 45), 1, 179)

    self.lastCapture = { pos = pos, ang = ang, fov = fov }

    local snippet = buildSnippet(pos, ang, fov)
    SetClipboardText(snippet)

    marauth.client:Notify(marauth.language:Get("scenes.capture.notify.copied", fov), MARAUTH_TYPE_TIP)
    MsgC(Color(120, 200, 255), "[Scene Capture] ", color_white, snippet .. "\n")

    return true
end

--- Cycles the captured FOV through the next preset value.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:RightClick(trace)
    if ( SERVER ) then return true end

    local client = self:GetOwner()
    if ( !IsValid(client) ) then return false end

    local current = self:GetClientNumber("fov", 45)
    local nextFov = FOV_PRESETS[1]
    for i = 1, #FOV_PRESETS do
        if ( FOV_PRESETS[i] == current ) then
            nextFov = FOV_PRESETS[(i % #FOV_PRESETS) + 1]
            break
        end
    end

    client:ConCommand("scene_capture_fov " .. nextFov)
    marauth.client:Notify(marauth.language:Get("scenes.capture.notify.fov", nextFov), MARAUTH_TYPE_NOTICE)

    return true
end

--- Reprints the last captured frame to console without overwriting the clipboard.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the reload was handled.
function TOOL:Reload(trace)
    if ( SERVER ) then return true end

    if ( !self.lastCapture ) then
        marauth.client:Notify(marauth.language:Get("scenes.capture.notify.none"), MARAUTH_TYPE_ALERT)
        return false
    end

    local snippet = buildSnippet(self.lastCapture.pos, self.lastCapture.ang, self.lastCapture.fov)
    MsgC(Color(120, 200, 255), "[Scene Capture] ", color_white, snippet .. "\n")
    marauth.client:Notify(marauth.language:Get("scenes.capture.notify.reprinted"), MARAUTH_TYPE_NOTICE)

    return true
end

if ( CLIENT ) then
    --- Draws the live eye marker and the last captured frame marker in the world.
    ---@realm client
    function TOOL:DrawPreview()
        local client = self:GetOwner()
        if ( !IsValid(client) ) then return end

        local pos = client:EyePos()
        local ang = client:EyeAngles()

        render.SetColorMaterial()
        render.DrawSphere(pos, 4, 12, 12, COLOR_LIVE)
        render.DrawLine(pos, pos + ang:Forward() * 64, COLOR_LIVE, true)

        if ( self.lastCapture ) then
            render.DrawSphere(self.lastCapture.pos, 5, 12, 12, COLOR_CAPTURED)
            render.DrawLine(self.lastCapture.pos,
                self.lastCapture.pos + self.lastCapture.ang:Forward() * 64,
                COLOR_CAPTURED, true)
        end
    end

    hook.Add("PostDrawTranslucentRenderables", "marauth.scene_capture.preview", function(bDepth, bSky)
        if ( bDepth or bSky ) then return end

        local client = marauth.client
        if ( !IsValid(client) ) then return end

        local wep = client:GetActiveWeapon()
        if ( !IsValid(wep) or wep:GetClass() != "gmod_tool" ) then return end
        if ( wep.GetMode and wep:GetMode() != "scene_capture" ) then return end

        local tool = wep.GetToolObject and wep:GetToolObject() or nil
        if ( !tool or !tool.GetOwner ) then return end

        tool:DrawPreview()
    end)
end

--- Builds the tool's context-panel controls (header and FOV slider).
---@realm client
---@param cpanel Panel The tool control panel.
function TOOL.BuildCPanel(cpanel)
    cpanel:AddControl("Header", {
        Text        = "#tool.scene_capture.name",
        Description = "#tool.scene_capture.desc",
    })

    cpanel:AddControl("Slider", {
        Label   = marauth.language:Get("scenes.tool.fov"),
        Command = "scene_capture_fov",
        Type    = "Integer",
        Min     = 1,
        Max     = 179,
    })
end

-- The framework's tool loader runs CreateConVars() before this file is included (see bootstrap/sh_file.lua PrimeEntityGlobal → create → Include order), meaning the per-tool convars never get made. Re-run it now that ClientConVar is populated.
TOOL:CreateConVars()
