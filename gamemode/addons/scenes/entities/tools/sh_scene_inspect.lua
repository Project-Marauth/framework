--- Scene inspection tool: pick the nearest registered scene to your aim. Reads `marauth.scenes:GetActiveScene()` for the current map, finds the scene whose `pos` is closest to the crosshair hit, and prints / copies its full definition. Pairs with the in-world visualizer in `client/vgui/debug.lua` - aim at any green start sphere and click.

TOOL.Category   = "Marauth"
TOOL.Name       = "#tool.scene_inspect.name"
TOOL.Command    = nil
TOOL.ConfigName = ""

TOOL.ClientConVar = {
    radius = "128",
}

if ( CLIENT ) then
    marauth.language:AddEngine("tool.scene_inspect.name", "scenes.tool.scene_inspect.name")
    marauth.language:AddEngine("tool.scene_inspect.desc", "scenes.tool.scene_inspect.desc")
    marauth.language:AddEngine("tool.scene_inspect.left", "scenes.tool.scene_inspect.left")
    marauth.language:AddEngine("tool.scene_inspect.right", "scenes.tool.scene_inspect.right")
    marauth.language:AddEngine("tool.scene_inspect.reload", "scenes.tool.scene_inspect.reload")

    TOOL.Information = {
        { name = "left" },
        { name = "right" },
        { name = "reload" },
    }
end

local COLOR_TARGET  = Color(80, 200, 255, 240)
local COLOR_PINNED  = Color(255, 200,  80, 240)
local COLOR_REJECT  = Color(180, 180, 180, 160)

local function formatVector(vec)
    return string.format("Vector(%d, %d, %d)",
        math.Round(vec.x), math.Round(vec.y), math.Round(vec.z))
end

local function formatAngle(ang)
    return string.format("Angle(%d, %d, %d)",
        math.Round(ang.p), math.Round(ang.y), math.Round(ang.r))
end

local function buildSceneSnippet(index, scene)
    local pos      = scene.pos      or vector_origin
    local ang      = scene.ang      or angle_zero
    local dir      = scene.dir      or vector_origin
    local angleDir = scene.angleDir or angle_zero
    local fov      = scene.fov      or 45

    return string.format(
        "-- scene index %d\n" ..
        "{\n" ..
        "    pos      = %s,\n" ..
        "    ang      = %s,\n" ..
        "    dir      = %s,\n" ..
        "    angleDir = %s,\n" ..
        "    fov      = %d,\n" ..
        "},",
        index,
        formatVector(pos),
        formatAngle(ang),
        formatVector(dir),
        formatAngle(angleDir),
        fov)
end

--- Returns the registered scene closest to `point`, plus its distance.
---@realm shared
---@param point Vector World point to measure against.
---@param radius number Maximum match distance.
---@return number|nil index Index of the nearest scene.
---@return table|nil scene The nearest scene definition.
---@return number|nil distance Distance from `point` to the scene.
local function findNearestScene(point, radius)
    local scenes = marauth.scenes:GetActiveScene()
    if ( !istable(scenes) ) then return nil end

    local bestIdx, bestScene, bestDist

    for i = 1, #scenes do
        local scene = scenes[i]
        if ( !istable(scene) or !isvector(scene.pos) ) then continue end

        local dist = scene.pos:Distance(point)
        if ( dist > radius ) then continue end

        if ( !bestDist or dist < bestDist ) then
            bestIdx, bestScene, bestDist = i, scene, dist
        end
    end

    return bestIdx, bestScene, bestDist
end

local function pickFromTrace(self, trace)
    if ( !trace or !trace.HitPos ) then return nil end

    local radius = math.max(8, self:GetClientNumber("radius", 128))

    return findNearestScene(trace.HitPos, radius)
end

--- Pins the nearest scene to the trace and copies its definition to the clipboard.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:LeftClick(trace)
    if ( SERVER ) then return true end

    local index, scene = pickFromTrace(self, trace)
    if ( !scene ) then
        marauth.client:Notify(marauth.language:Get("scenes.inspect.notify.none"), MARAUTH_TYPE_ALERT)
        return false
    end

    self.pinnedIndex = index

    local snippet = buildSceneSnippet(index, scene)
    SetClipboardText(snippet)

    marauth.client:Notify(marauth.language:Get("scenes.inspect.notify.copied", index), MARAUTH_TYPE_TIP)
    MsgC(Color(120, 200, 255), "[Scene Inspect] ", color_white, snippet .. "\n")

    return true
end

--- Pins the nearest scene to the trace and prints its definition to console.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the click was handled.
function TOOL:RightClick(trace)
    if ( SERVER ) then return true end

    local index, scene = pickFromTrace(self, trace)
    if ( !scene ) then
        marauth.client:Notify(marauth.language:Get("scenes.inspect.notify.noneright"), MARAUTH_TYPE_ALERT)
        return false
    end

    self.pinnedIndex = index

    local snippet = buildSceneSnippet(index, scene)
    MsgC(Color(120, 200, 255), "[Scene Inspect] ", color_white, snippet .. "\n")
    marauth.client:Notify(marauth.language:Get("scenes.inspect.notify.printed", index), MARAUTH_TYPE_NOTICE)

    return true
end

--- Clears the currently pinned scene selection.
---@realm shared
---@param trace table Tool trace result.
---@return boolean bHandled Whether the reload was handled.
function TOOL:Reload(trace)
    if ( SERVER ) then return true end

    if ( !self.pinnedIndex ) then return false end

    self.pinnedIndex = nil
    marauth.client:Notify(marauth.language:Get("scenes.inspect.notify.cleared"), MARAUTH_TYPE_NOTICE)

    return true
end

--- Clears the pinned selection when the tool is holstered.
---@realm shared
function TOOL:Holster()
    self.pinnedIndex = nil
end

if ( CLIENT ) then
    --- Draws spheres for every registered scene, highlighting the hovered and pinned entries.
    ---@realm client
    function TOOL:DrawPreview()
        local client = self:GetOwner()
        if ( !IsValid(client) ) then return end

        local scenes = marauth.scenes:GetActiveScene()
        if ( !istable(scenes) ) then return end

        local trace = client:GetEyeTrace()
        local hovered = trace and trace.HitPos
            and select(1, findNearestScene(trace.HitPos, math.max(8, self:GetClientNumber("radius", 128))))
            or nil

        render.SetColorMaterial()

        for i = 1, #scenes do
            local scene = scenes[i]
            if ( !istable(scene) or !isvector(scene.pos) ) then continue end

            local color = COLOR_REJECT
            if ( i == self.pinnedIndex ) then
                color = COLOR_PINNED
            elseif ( i == hovered ) then
                color = COLOR_TARGET
            end

            render.DrawSphere(scene.pos, 8, 16, 16, color)
        end
    end

    hook.Add("PostDrawTranslucentRenderables", "marauth.scene_inspect.preview", function(bDepth, bSky)
        if ( bDepth or bSky ) then return end

        local client = marauth.client
        if ( !IsValid(client) ) then return end

        local wep = client:GetActiveWeapon()
        if ( !IsValid(wep) or wep:GetClass() != "gmod_tool" ) then return end
        if ( wep.GetMode and wep:GetMode() != "scene_inspect" ) then return end

        local tool = wep.GetToolObject and wep:GetToolObject() or nil
        if ( !tool or !tool.GetOwner ) then return end

        tool:DrawPreview()
    end)
end

--- Builds the tool's context-panel controls (header and pick-radius slider).
---@realm client
---@param cpanel Panel The tool control panel.
function TOOL.BuildCPanel(cpanel)
    cpanel:AddControl("Header", {
        Text        = "#tool.scene_inspect.name",
        Description = "#tool.scene_inspect.desc",
    })

    cpanel:AddControl("Slider", {
        Label   = marauth.language:Get("scenes.tool.scene_inspect.radius"),
        Command = "scene_inspect_radius",
        Type    = "Integer",
        Min     = 16,
        Max     = 1024,
    })
end

TOOL:CreateConVars()
