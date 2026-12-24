---@class marauth.edges
--- The rounded-corner shader. The world's lighting is already in the frame by the time this runs, so each side of a corner is eased toward the colour of the other and the outline stays as it was. See tools/shaders/marauth_edges2_ps2x.hlsl.
---@field directFrame number The last frame in which the corners were drawn without waiting for GShader.
---@field rebuiltFrame number The last frame in which GShader rebuilt its own buffers and the corners were drawn from its event.
---@field material IMaterial|false|nil The built material, false when this client cannot draw through the shader, nil before the first try.
marauth.edges = marauth.edges or {}
marauth.edges.material = nil
marauth.edges.rebuiltFrame = marauth.edges.rebuiltFrame or 0
marauth.edges.directFrame = marauth.edges.directFrame or 0

local EDGES = marauth.edges

--- Compiled shaders, both built by tools/shaders/build_shaders.ps1.
local PIXEL_SHADER = "marauth_edges2_ps30"
local VERTEX_SHADER = "marauth_edges_vs30"

--- Lowest DirectX level that runs shader model 3, and the one from which GShader does not load.
local MIN_DX_LEVEL = 95
local MAX_DX_LEVEL = 110

--- Largest corner on screen in pixels, so a wall right in front of the player does not smear.
local MAX_PIXELS = 48

--- Cosine of the angle between two faces at which a corner starts to be rounded and at which it is rounded fully. Shallower bends are the facets of curved models, which are shaded smoothly already.
local COS_START = math.cos(math.rad(32))
local COS_FULL = math.cos(math.rad(60))

--- Keys the material is built from. The depth view is raw numbers, so it must be read linearly.
local MATERIAL_TEMPLATE = {
    ["$basetexture"] = "_rt_FullFrameFB",
    ["$texture1"] = "_rt_ResolvedFullFrameDepth",
    ["$linearread_texture1"] = "1",
    ["$ignorez"] = "1",
    ["$vertextransform"] = "1",
}

--- Views of the debug console variable: 1 shows where corners are rounded, 2 the rounded normals.
local cvDebug = CreateClientConVar("marauth_edges_debug", "0", false, false, "Edge smoothing debug view: 0 off, 1 mask, 2 rounded normals.", 0, 2)

marauth.option:Add("edges.enabled", "boolean", false, {
    networked = false,
    category = "@edges.category.interface",
    name = "@edges.option.enabled",
    description = "@edges.option.enabled.description",
    OnChanged = function()
        EDGES:UpdateBuffers()
    end,
})

marauth.option:Add("edges.radius", "number", 3, {
    networked = false,
    category = "@edges.category.interface",
    name = "@edges.option.radius",
    description = "@edges.option.radius.description",
    min = 0.5,
    max = 8,
    decimals = 1,
    step = 0.1,
})

marauth.option:Add("edges.strength", "number", 1, {
    networked = false,
    category = "@edges.category.interface",
    name = "@edges.option.strength",
    min = 0,
    max = 1,
    decimals = 2,
    step = 0.05,
})

marauth.option:Add("edges.highlight", "number", 0.15, {
    networked = false,
    category = "@edges.category.interface",
    name = "@edges.option.highlight",
    description = "@edges.option.highlight.description",
    min = 0,
    max = 1,
    decimals = 2,
    step = 0.05,
})

--- Whether the player has the effect on.
---@realm client
---@return boolean bEnabled
function EDGES:IsEnabled()
    return marauth.option:Get("edges.enabled", false) == true
end

--- Whether this client can run the shader at all: GShader is installed and the renderer is one it supports.
---@realm client
---@return boolean bSupported
function EDGES:IsSupported()
    local level = render.GetDXLevel()

    return level >= MIN_DX_LEVEL and level < MAX_DX_LEVEL and istable(shaderlib) and isfunction(shaderlib.CanDrawEffects)
end

--- Switches GShader's depth buffer setting on while the effect is on. With it off, GShader removes every hook that asks the engine for the depth view, this addon's included.
---@realm client
function EDGES:UpdateBuffers()
    if ( !self:IsEnabled() or !self:IsSupported() ) then return end

    local cvar = GetConVar("r_shaderlib_depthbuffer")
    if ( cvar and !cvar:GetBool() ) then
        RunConsoleCommand("r_shaderlib_depthbuffer", "1")
    end
end

--- Builds the material the first time it is needed and remembers the outcome.
---@realm client
---@return IMaterial|nil material
function EDGES:GetMaterial()
    if ( self.material != nil ) then return self.material or nil end

    local pixshader = marauth.hud:ResolveShader(PIXEL_SHADER)
    local vertexshader = marauth.hud:ResolveShader(VERTEX_SHADER)
    if ( !pixshader or !vertexshader ) then
        self.material = false
        return nil
    end

    local keyValues = table.Copy(MATERIAL_TEMPLATE)
    keyValues["$pixshader"] = pixshader
    keyValues["$vertexshader"] = vertexshader

    self.material = CreateMaterial("marauth_edges_" .. pixshader .. "_" .. vertexshader, "screenspace_general", keyValues)

    return self.material
end

--- Writes this view's camera and the player's settings into the shader. The view's horizontal field of view is already adjusted for the aspect ratio, so it pairs with the width.
---@realm client
---@param material IMaterial
---@param viewSetup table
function EDGES:ApplyConstants(material, viewSetup)
    local angles = viewSetup.angles
    local width, height = ScrW(), ScrH()
    local halfView = math.tan(math.rad(math.Clamp(viewSetup.fov, 1, 179)) * 0.5)

    material:SetFloat("$c0_x", halfView)
    material:SetFloat("$c0_y", halfView * height / width)
    material:SetFloat("$c0_z", width * 0.5 / halfView)
    material:SetFloat("$c0_w", math.Clamp(marauth.option:Get("edges.radius", 3), 0.5, 8))

    material:SetFloat("$c1_x", angles:Right().z)
    material:SetFloat("$c1_y", -angles:Up().z)
    material:SetFloat("$c1_z", angles:Forward().z)
    material:SetFloat("$c1_w", cvDebug:GetInt())

    material:SetFloat("$c2_x", math.Clamp(marauth.option:Get("edges.strength", 1), 0, 1))
    material:SetFloat("$c2_y", math.Clamp(marauth.option:Get("edges.highlight", 0.15), 0, 1))
    material:SetFloat("$c2_z", MAX_PIXELS)

    material:SetFloat("$c3_x", 1 / width)
    material:SetFloat("$c3_y", 1 / height)
    material:SetFloat("$c3_z", COS_START)
    material:SetFloat("$c3_w", COS_FULL)
end

--- Rounds the corners of the view being drawn, from the engine's depth view alone.
---@realm client
---@param viewSetup? table The view being drawn, looked up when left out.
function EDGES:Render(viewSetup)
    if ( !self:IsEnabled() or !self:IsSupported() ) then return end

    viewSetup = viewSetup or render.GetViewSetup()
    if ( !shaderlib.CanDrawEffects(viewSetup) ) then return end

    local material = self:GetMaterial()
    if ( !material ) then return end

    self:ApplyConstants(material, viewSetup)

    render.UpdateScreenEffectTexture()

    cam.Start2D()
        render.SetMaterial(material)
        render.DrawScreenQuad()
    cam.End2D()
end

--- Draws from GShader's event, which keeps the order right while weather passes are drawing: they come one event later.
---@realm client
---@param viewSetup? table
function EDGES:RenderRebuilt(viewSetup)
    local frame = FrameNumber()
    self.rebuiltFrame = frame

    if ( self.directFrame != frame ) then self:Render(viewSetup) end
end

--- Draws straight from the engine's event while GShader is not rebuilding anything, which is most of the time in clear weather. The frame before decides, because this can run ahead of GShader's own hook on the same event.
---@realm client
function EDGES:RenderDirect()
    local frame = FrameNumber()
    if ( frame - self.rebuiltFrame <= 1 ) then return end

    self.directFrame = frame
    self:Render()
end

--- Lets performance mode turn the effect off. Called once everything has loaded, because the performance addon loads after this one.
---@realm client
function EDGES:RegisterPerformancePart()
    if ( !istable(marauth.performance) or !isfunction(marauth.performance.Register) ) then return end

    marauth.performance:Register("edges", {
        label = "@edges.performance",
        order = 20,
        Apply = function()
            marauth.option:Set("edges.enabled", false)
        end,
        IsApplied = function()
            return !EDGES:IsEnabled()
        end,
    })
end
