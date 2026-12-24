--- The shader catalogue and the layer registry that binds shaders to slices of the HUD. Shared rather than client-only so a schema can register from an `sh_` file without guarding the realm; the server keeps the definitions and never builds a material.
---@realm shared

-- The id of the pass-through entry. A layer bound to it skips the render target and the blit entirely, so it is also what an unavailable or unknown binding falls back to.
MARAUTH_HUD_SHADER_NONE = "none"

-- The pass a layer draws in. `HUD` sits above the 3D scene and below VGUI; `OVERLAY` sits above all VGUI.
MARAUTH_HUD_PASS_HUD = "hud"
MARAUTH_HUD_PASS_OVERLAY = "overlay"

-- Bounds on a layer's curvature. Beyond roughly this much the warp folds the surface over itself faster than the shader can keep the screen edges pinned, and the result is a smear rather than a curve.
MARAUTH_HUD_CURVATURE_LIMIT = 0.35

-- Order given to a layer that does not declare one. Layers sort ascending, so a layer meant to sit under the framework's own asks for something below this.
MARAUTH_HUD_ORDER_DEFAULT = 100

--- Registers a HUD shader, making it available for a layer to bind to. Re-registering an id replaces the definition in place, so a schema may retune a built-in without removing it. The `pixshader` names a compiled `.vcs` by its basename without the extension. The file ships in a gamemode's `content/`, a folder addon or a Workshop item; the client works out a name it can draw through it under before ever doing so (`ResolveShader`) and falls back to an unshaded layer when there is none.
---@realm shared
---@param id string Unique identifier, named by a layer's `shader` field.
---@param definition table Shader definition. Fields: `name` string display label; `description` string one-line summary; `pixshader` string compiled shader basename, omitted for a pass-through entry; `curvature` number signed curvature at full intensity, negative wraps the surface toward the viewer and positive bulges it away; `params` table of up to five default numbers passed to the shader as its A-E parameters; `GetParams` function(definition, intensity) returning those five numbers instead, for a shader whose parameters scale with intensity; `materialData` table of extra VMT keyvalues; `bloom` table of `blur` and `passes`, which hands the shader a blurred half-size copy of the layer as `$texture1`, with `blur` in pixels at 1080p.
function marauth.hud:RegisterShader(id, definition)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[HUD] RegisterShader requires a non-empty id\n")
        return
    end

    if ( !istable(definition) ) then
        marauth.util:PrintError("[HUD] Shader '" .. id .. "' definition must be a table\n")
        return
    end

    if ( definition.pixshader != nil and ( !isstring(definition.pixshader) or definition.pixshader == "" ) ) then
        marauth.util:PrintError("[HUD] Shader '" .. id .. "' declares a non-string pixshader\n")
        return
    end

    definition.id = id
    definition.name = isstring(definition.name) and definition.name or id
    definition.curvature = math.Clamp(tonumber(definition.curvature) or 0, -MARAUTH_HUD_CURVATURE_LIMIT, MARAUTH_HUD_CURVATURE_LIMIT)

    self.shaders[id] = definition
end

--- Looks up a registered shader definition.
---@realm shared
---@param id string The shader id.
---@return table|nil definition The definition, or nil when nothing is registered under that id.
function marauth.hud:GetShader(id)
    if ( !isstring(id) ) then return nil end

    return self.shaders[id]
end

-- Rebuilds one pass's draw list. Layers sort by `order` and break ties on id, so the sequence a pass draws in is a property of the registrations rather than of the order the loader happened to walk the files in.
local function rebuildPass(hud, pass)
    local ids = {}

    for id, layer in pairs(hud.layers) do
        if ( layer.pass == pass ) then
            ids[#ids + 1] = id
        end
    end

    table.sort(ids, function(a, b)
        local left, right = hud.layers[a], hud.layers[b]
        if ( left.order == right.order ) then return a < b end

        return left.order < right.order
    end)

    hud.passes[pass] = ids
end

--- Registers a HUD layer: a named slice of the HUD, the hook its painters draw on, and the shader it is drawn through. Everything listening on `event` is painted into an offscreen target and blitted back through `shader`, so a layer is the unit at which the look of the HUD is decided. Re-registering an id replaces the definition and re-sorts its pass.
---
--- A layer bound to `none`, or one whose shader is missing, costs nothing: its event fires with nothing pushed and its painters draw straight to the screen.
---@realm shared
---@param id string Unique layer identifier.
---@param definition table Layer definition. Fields: `event` string the hook name painters draw on, required; `pass` string `MARAUTH_HUD_PASS_HUD` (above the world, the default) or `MARAUTH_HUD_PASS_OVERLAY` (above all VGUI); `shader` string shader id, default `none`; `intensity` number 0-1 scaling the shader's curvature and parameters, default 1; `edgeFade` number 0-1 dimming the outer half of the layer, default 0; `tint` Color applied to the whole layer; `params` table overriding the shader's own A-E parameters; `order` number draw order within the pass, ascending, default `MARAUTH_HUD_ORDER_DEFAULT`; `enabled` function(layer) gate consulted every frame.
function marauth.hud:RegisterLayer(id, definition)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[HUD] RegisterLayer requires a non-empty id\n")
        return
    end

    if ( !istable(definition) ) then
        marauth.util:PrintError("[HUD] Layer '" .. id .. "' definition must be a table\n")
        return
    end

    if ( !isstring(definition.event) or definition.event == "" ) then
        marauth.util:PrintError("[HUD] Layer '" .. id .. "' must declare the event its painters draw on\n")
        return
    end

    definition.id = id
    definition.pass = definition.pass == MARAUTH_HUD_PASS_OVERLAY and MARAUTH_HUD_PASS_OVERLAY or MARAUTH_HUD_PASS_HUD
    definition.shader = isstring(definition.shader) and definition.shader or MARAUTH_HUD_SHADER_NONE
    definition.intensity = math.Clamp(tonumber(definition.intensity) or 1, 0, 1)
    definition.edgeFade = math.Clamp(tonumber(definition.edgeFade) or 0, 0, 1)
    definition.order = tonumber(definition.order) or MARAUTH_HUD_ORDER_DEFAULT

    local previous = self.layers[id]
    self.layers[id] = definition

    rebuildPass(self, definition.pass)

    if ( previous and previous.pass != definition.pass ) then
        rebuildPass(self, previous.pass)
    end
end

--- Binds an existing layer to a different shader, optionally retuning it at the same time. The one call a schema needs to restyle the framework's own HUD without re-declaring the layer.
---@realm shared
---@param id string The layer id.
---@param shaderID string The shader id to bind, or `MARAUTH_HUD_SHADER_NONE` to leave the layer unshaded.
---@param options? table Any of `intensity`, `edgeFade`, `tint`, `params`, `order`, `enabled` to apply alongside the binding.
function marauth.hud:SetLayerShader(id, shaderID, options)
    local layer = self.layers[id]
    if ( !layer ) then
        marauth.util:PrintError("[HUD] SetLayerShader: no layer registered as '" .. tostring(id) .. "'\n")
        return
    end

    layer.shader = isstring(shaderID) and shaderID or MARAUTH_HUD_SHADER_NONE

    if ( !istable(options) ) then return end

    for key, value in pairs(options) do
        layer[key] = value
    end

    layer.intensity = math.Clamp(tonumber(layer.intensity) or 1, 0, 1)
    layer.edgeFade = math.Clamp(tonumber(layer.edgeFade) or 0, 0, 1)
    layer.order = tonumber(layer.order) or MARAUTH_HUD_ORDER_DEFAULT

    rebuildPass(self, layer.pass)
end

--- Looks up a registered layer definition.
---@realm shared
---@param id string The layer id.
---@return table|nil layer The definition, or nil when nothing is registered under that id.
function marauth.hud:GetLayer(id)
    if ( !isstring(id) ) then return nil end

    return self.layers[id]
end

-- The one player-facing setting, and deliberately not a shader picker: how the HUD looks is the schema's decision, so this only says whether the shading runs at all. It exists because a layer costs a render target and a fullscreen blit per frame, and a client on weak hardware needs a way out that does not involve turning the HUD off.
marauth.option:Add("hud.effects", "boolean", true, {
    networked = false,
    category = "@hud.category.interface",
    name = "@hud.option.effects"
})

-- For players recording or streaming: takes the marks that are not part of the game off the screen, which are the build-stage marker and whatever a schema lays over the picture to identify a build or its player. The HUD itself stays, since it is what a recording is usually of.
marauth.option:Add("hud.videoMode", "boolean", false, {
    networked = false,
    category = "@hud.category.interface",
    name = "@hud.option.video_mode"
})

--- Whether the local player has asked for a clean picture to record. Anything that stamps the screen with a build, a date, a clock or the player's identity should stay off it while this is true.
---@realm client
---@return boolean bVideoMode
function marauth.hud:IsVideoMode()
    return marauth.option:Get("hud.videoMode", false) == true
end

--- Scales the cathode-ray tube's scanlines, convergence error and mains flicker with the layer's intensity, while leaving the scanline pitch alone: the lines of a picture tube get fainter as the effect is dialled down, they do not get further apart.
---@realm shared
---@param definition table The shader definition.
---@param intensity number The layer's resolved intensity, 0-1.
---@return number scanlineStrength
---@return number phosphorSplit
---@return number flicker
---@return number scanlinePeriod
local function crtParams(definition, intensity)
    return 0.45 * intensity, 2.5 * intensity, 0.05 * intensity, 3
end

--- Scales the hologram's fringing, sweep brightness, scanlines and flicker with the layer's intensity. The sweep's speed is left alone so the band keeps travelling at a constant rate however faint it is.
---@realm shared
---@param definition table The shader definition.
---@param intensity number The layer's resolved intensity, 0-1.
---@return number fringe
---@return number sweepSpeed
---@return number sweepBrightness
---@return number scanlineStrength
---@return number flicker
local function hologramParams(definition, intensity)
    return 3 * intensity, 0.25, 0.7 * intensity, 0.5 * intensity, 0.14 * intensity
end

--- Scales how often the failing display tears and how far, while holding the band height and the step rate steady: at a low intensity the picture should break rarely and slightly, not slowly.
---@realm shared
---@param definition table The shader definition.
---@param intensity number The layer's resolved intensity, 0-1.
---@return number tearReach
---@return number burstChance
---@return number bandHeight
---@return number colorSplit
---@return number stepsPerSecond
local function glitchParams(definition, intensity)
    return 30 * intensity, 0.35 * intensity, 6, 4 * intensity, 12
end

--- Scales the glass's bloom, scanlines and flicker with the layer's intensity.
---@realm shared
---@param definition table The shader definition.
---@param intensity number The layer's resolved intensity, 0-1.
---@return number bloomStrength
---@return number scanlineStrength
---@return number flicker
local function glassParams(definition, intensity)
    return 0.85 * intensity, 0.09 * intensity, 0.03 * intensity
end

--- Scales the soft-focus blur radius with the layer's intensity and widens the sharp centre as the effect weakens, so a low intensity reads as a slightly soft rim rather than as a uniformly hazy screen.
---@realm shared
---@param definition table The shader definition.
---@param intensity number The layer's resolved intensity, 0-1.
---@return number blurRadius
---@return number sharpRadius
local function focusParams(definition, intensity)
    return 4 * intensity, Lerp(intensity, 0.8, 0.3)
end

-- The shaders the framework ships. Registered from one table so a schema reading this file sees the whole catalogue at once, and so adding one is a table entry rather than another call site.
local BUILTIN = {
    {
        id = MARAUTH_HUD_SHADER_NONE,
        name = "@hud.shader.none.name",
        description = "@hud.shader.none.description"
    },
    {
        id = "curve",
        name = "@hud.shader.curve.name",
        description = "@hud.shader.curve.description",
        pixshader = "marauth_hud_curve_ps20b",
        curvature = -0.10
    },
    {
        id = "barrel",
        name = "@hud.shader.barrel.name",
        description = "@hud.shader.barrel.description",
        pixshader = "marauth_hud_curve_ps20b",
        curvature = 0.09
    },
    {
        id = "cylinder",
        name = "@hud.shader.cylinder.name",
        description = "@hud.shader.cylinder.description",
        pixshader = "marauth_hud_cylinder_ps20b",
        curvature = -0.08,
        params = { 0.35 }
    },
    {
        id = "crt",
        name = "@hud.shader.crt.name",
        description = "@hud.shader.crt.description",
        pixshader = "marauth_hud_crt_ps20b",
        curvature = 0.08,
        GetParams = crtParams
    },
    {
        id = "hologram",
        name = "@hud.shader.hologram.name",
        description = "@hud.shader.hologram.description",
        pixshader = "marauth_hud_hologram_ps20b",
        curvature = -0.09,
        GetParams = hologramParams
    },
    {
        id = "glass",
        name = "@hud.shader.glass.name",
        description = "@hud.shader.glass.description",
        pixshader = "marauth_hud_glass_ps20b",
        bloom = { blur = 3.2, passes = 2 },
        materialData = {
            ["$texture1"] = "_rt_FullFrameFB",
            ["$linearread_texture1"] = "1"
        },
        GetParams = glassParams
    },
    {
        id = "glitch",
        name = "@hud.shader.glitch.name",
        description = "@hud.shader.glitch.description",
        pixshader = "marauth_hud_glitch_ps20b",
        curvature = -0.06,
        GetParams = glitchParams
    },
    {
        id = "focus",
        name = "@hud.shader.focus.name",
        description = "@hud.shader.focus.description",
        pixshader = "marauth_hud_focus_ps20b",
        curvature = -0.08,
        GetParams = focusParams
    }
}

for i = 1, #BUILTIN do
    local definition = BUILTIN[i]
    marauth.hud:RegisterShader(definition.id, definition)
end

-- The two layers the framework's own HUD draws on, both unshaded out of the box. The framework ships no look of its own: a schema picks one with `marauth.hud:SetLayerShader("hud", "curve")`, or registers layers of its own beside these.
marauth.hud:RegisterLayer("hud", {
    event = "HUDPaintShaded",
    pass = MARAUTH_HUD_PASS_HUD
})

marauth.hud:RegisterLayer("overlay", {
    event = "PostRenderShaded",
    pass = MARAUTH_HUD_PASS_OVERLAY
})
