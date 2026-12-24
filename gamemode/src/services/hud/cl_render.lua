--- The render pass behind the HUD layers: one offscreen target shared by every layer, one material per shader, and the blit that puts the two together. Everything a schema touches is in `sh_hud.lua`; this file is the machinery.
---@realm client

-- Texture flags for the surface target: trilinear, no mips, and clamped on both axes. The clamp is what keeps a warp that reaches a hair past the edge from wrapping around and smearing the opposite side into it, which the on-surface mask alone would not catch because the bilinear filter fetches its neighbours before the mask is ever applied.
local TARGET_FLAGS = bit.bor(2, 256, 4, 8)

-- Wrap point for the time constant. `frac` loses its precision once the value it is given grows large, and every animated shader here drives its motion through one, so the clock is folded back before it reaches them.
local TIME_WRAP = 1000

-- The pixel shader behind the `curve` and `barrel` registrations, the only one whose warp `ScreenToLayer` can follow.
local CURVE_PIXSHADER = "marauth_hud_curve_ps20b"

---@type table<string, IMaterial> Materials keyed by shader id, built on first use.
marauth.hud.materials = marauth.hud.materials or {}

---@type table<string, table> What is known about each compiled shader, keyed by pixshader name: `contents` (the file's bytes, nil when it is not mounted at all), `bLoadable` (the engine can load it under its own name), `resolved` (the name it can be drawn through, false when there is none) and `bWarned`.
marauth.hud.shaderFiles = marauth.hud.shaderFiles or {}

-- Search paths the engine reads a compiled shader from, each one measured: the game folder, a folder addon or the content of the gamemode being played, and mounted addon archives. A file Lua finds on GAME and on none of these, as in the download folder or in a gamemode folder the client is not playing under that name, can be bound to a material and nothing is drawn through it.
local SHADER_PATHS = { "MOD", "THIRDPARTY", "WORKSHOP" }

-- The VMT the surface material is built from. `$vertextransform` is what makes `render.DrawScreenQuad` land as a fullscreen quad rather than collapsing into a corner, `$ignorez` keeps it from being depth-culled, and the linear read/write pair disables the engine's gamma correction so the blit returns the colours the HUD was drawn in.
local MATERIAL_TEMPLATE = {
    ["$pixshader"] = "",
    ["$basetexture"] = "",

    ["$ignorez"] = "1",
    ["$vertexcolor"] = "1",
    ["$vertextransform"] = "1",

    ["$copyalpha"] = "0",
    ["$alpha_blend_color_overlay"] = "0",
    ["$alpha_blend"] = "1",

    ["$linearwrite"] = "1",
    ["$linearread_basetexture"] = "1"
}

--- Encodes an unsigned 32-bit integer as four little-endian bytes.
---@param value number
---@return string bytes
local function packUInt32(value)
    return string.char(bit.band(value, 0xFF), bit.band(bit.rshift(value, 8), 0xFF), bit.band(bit.rshift(value, 16), 0xFF), bit.band(bit.rshift(value, 24), 0xFF))
end

--- Packs one file into the smallest addon archive the game will mount. In order: the format's magic and version, an owner id and a timestamp left at zero, an empty list of required content, the title, an empty description, the author, the addon version, one file entry (its number, path, 64-bit size and a checksum left at zero), the zero that closes the file list, the file itself and a closing checksum left at zero.
---@param title string Addon title.
---@param path string Path the file is mounted at.
---@param contents string The file's bytes.
---@return string archive
local function packAddon(title, path, contents)
    return table.concat({
        "GMAD", string.char(3),
        packUInt32(0), packUInt32(0),
        packUInt32(0), packUInt32(0),
        "\0",
        title, "\0",
        "\0",
        "marauth\0",
        packUInt32(1),
        packUInt32(1), path, "\0", packUInt32(#contents), packUInt32(0), packUInt32(0),
        packUInt32(0),
        contents,
        packUInt32(0),
    })
end

--- Mounts a compiled shader's bytes from the data folder under a name of their own and returns that name, or nil when the archive would not mount. The name carries the bytes' checksum, because the engine keeps the first shader it loads under a name until the game is closed, so a rebuilt shader has to be a different file to it. It is lower case, as every file name in the data folder is. Archives left behind by earlier builds of the same shader are deleted.
---@param pixshader string Compiled shader basename.
---@param contents string The compiled shader's bytes.
---@return string|nil resolved
local function mountShader(pixshader, contents)
    local name = string.lower(pixshader)
    local resolved = util.CRC(contents) .. "_" .. name
    local path = "shaders/fxc/" .. resolved .. ".vcs"
    if ( file.Exists(path, "GAME") ) then return resolved end

    local archive = "marauth_shader_" .. resolved .. ".gma"
    file.Write(archive, packAddon(resolved, path, contents))

    if ( !game.MountGMA("data/" .. archive) ) then return nil end

    for _, other in ipairs(file.Find("marauth_shader_*.gma", "DATA")) do
        if ( other != archive and string.match(other, "^marauth_shader_%d+_(.+)%.gma$") == name ) then
            file.Delete(other)
        end
    end

    return resolved
end

--- Reads a compiled shader once and works out whether the engine can load it under its own name, which it can when one of its own search paths holds the same bytes Lua sees.
---@param hud table `marauth.hud`.
---@param pixshader string Compiled shader basename.
---@return table entry See `shaderFiles`.
local function inspectShader(hud, pixshader)
    local entry = hud.shaderFiles[pixshader]
    if ( entry ) then return entry end

    local path = "shaders/fxc/" .. pixshader .. ".vcs"
    local contents = file.Read(path, "GAME")
    if ( contents == "" ) then
        contents = nil
    end

    entry = { contents = contents, bLoadable = false }

    if ( contents ) then
        for i = 1, #SHADER_PATHS do
            if ( file.Read(path, SHADER_PATHS[i]) == contents ) then
                entry.bLoadable = true
                break
            end
        end
    end

    hud.shaderFiles[pixshader] = entry

    return entry
end

--- Prints one warning about a compiled shader, however often it is asked after.
---@param entry table The shader's `shaderFiles` entry.
---@param pixshader string Compiled shader basename.
---@param consequence string What is wrong and what follows from it, completing the sentence.
local function warnShader(entry, pixshader, consequence)
    if ( entry.bWarned ) then return end

    entry.bWarned = true
    marauth.util:PrintWarning("[HUD] Compiled shader \"shaders/fxc/" .. pixshader .. ".vcs\" " .. consequence .. "\n")
end

--- Whether the engine can load a compiled shader under its own name, for code that binds a material to that name directly. A shader that never shipped, or one that is not on a path the engine loads shaders from, would otherwise leave it drawing through a material that puts nothing on screen. Checked once per shader name and remembered. `ResolveShader` goes further and makes the second kind drawable.
---@realm client
---@param pixshader string Compiled shader basename, without the extension.
---@return boolean bAvailable
function marauth.hud:IsShaderAvailable(pixshader)
    if ( !isstring(pixshader) or pixshader == "" ) then return false end

    local entry = inspectShader(self, pixshader)
    if ( !entry.bLoadable ) then
        warnShader(entry, pixshader, entry.contents and "is not on a path the engine loads shaders from; anything bound to it by name will draw unshaded." or "is not mounted; anything bound to it will draw unshaded.")
    end

    return entry.bLoadable
end

--- Returns the name a material has to pass as `$pixshader` to draw through a compiled shader, or nil when this client cannot draw through it. Usually that is the shader's own name. A shader Lua can read and the engine cannot load, which is what happens to a schema's `content/` when the client's gamemode folder is not named after the gamemode the server runs, is mounted from the data folder under a name of its own instead. Worked out once per shader name and remembered.
---@realm client
---@param pixshader string Compiled shader basename, without the extension.
---@return string|nil resolved
function marauth.hud:ResolveShader(pixshader)
    if ( !isstring(pixshader) or pixshader == "" ) then return nil end

    local entry = inspectShader(self, pixshader)
    if ( entry.resolved != nil ) then return entry.resolved or nil end

    if ( entry.bLoadable ) then
        entry.resolved = pixshader
    elseif ( entry.contents ) then
        entry.resolved = mountShader(pixshader, entry.contents) or false
        warnShader(entry, pixshader, entry.resolved and "is not on a path the engine loads shaders from; drawing through a copy mounted as \"" .. entry.resolved .. "\"." or "is not on a path the engine loads shaders from and a copy would not mount; anything bound to it will draw unshaded.")
    else
        entry.resolved = false
        warnShader(entry, pixshader, "is not mounted; anything bound to it will draw unshaded.")
    end

    return entry.resolved or nil
end

--- Builds (and thereafter returns) the material for one shader definition. A definition without a `pixshader`, or whose compiled shader this client cannot draw through, yields nil and puts the layer on the unshaded path. The material is named after the shader it draws through as well as the definition, because the engine hands back an existing material of the same name with the keys it was first built with.
---@realm client
---@param definition table The shader definition.
---@return IMaterial|nil material
function marauth.hud:GetMaterial(definition)
    local pixshader = definition.pixshader and self:ResolveShader(definition.pixshader)
    if ( !pixshader ) then return nil end

    local cached = self.materials[definition.id]
    if ( cached ) then return cached end

    local keyValues = table.Copy(MATERIAL_TEMPLATE)
    keyValues["$pixshader"] = pixshader

    if ( istable(definition.materialData) ) then
        for key, value in pairs(definition.materialData) do
            keyValues[key] = value
        end
    end

    local material = CreateMaterial("marauth_hud_surface_" .. definition.id .. "_" .. pixshader, "screenspace_general", keyValues)
    self.materials[definition.id] = material

    local target = self:GetRenderTarget()
    if ( target ) then
        material:SetTexture("$basetexture", target)
    end

    return material
end

--- The offscreen target every layer is painted into, allocated on first use. One target serves all of them, because a layer is fully blitted back to the screen before the next one starts drawing. Named per resolution so a resize hands back a fresh target rather than a stale one at the old size.
---@realm client
---@return ITexture|nil target
function marauth.hud:GetRenderTarget()
    if ( self.target ) then return self.target end

    local scrW, scrH = ScrW(), ScrH()
    if ( scrW < 1 or scrH < 1 ) then return nil end

    self.target = GetRenderTargetEx(
        "marauth_hud_surface_" .. scrW .. "x" .. scrH,
        scrW, scrH,
        RT_SIZE_LITERAL,
        MATERIAL_RT_DEPTH_SEPARATE,
        TARGET_FLAGS,
        0,
        IMAGE_FORMAT_RGBA8888
    )

    return self.target
end

--- The half-size target a shader's bloom is blurred into, allocated on first use. Half size rather than smaller because a bilinear copy reads every source texel at this scale, so a thin line cannot fall between samples and shimmer as it moves.
---@realm client
---@return ITexture|nil target
function marauth.hud:GetBloomTarget()
    if ( self.bloomTarget ) then return self.bloomTarget end

    local scrW, scrH = ScrW(), ScrH()
    if ( scrW < 2 or scrH < 2 ) then return nil end

    self.bloomTarget = GetRenderTargetEx(
        "marauth_hud_bloom_" .. scrW .. "x" .. scrH,
        math.floor(scrW / 2), math.floor(scrH / 2),
        RT_SIZE_LITERAL,
        MATERIAL_RT_DEPTH_NONE,
        TARGET_FLAGS,
        0,
        IMAGE_FORMAT_RGBA8888
    )

    return self.bloomTarget
end

--- Copies the painted layer into the bloom target, blurs it and hands it to the shader. The size of the blur follows the screen, so a bloom covers the same share of it at any resolution. The blur has to stay inside the push: it leaves its own target bound when it finishes, and outside the push that sends the layer's blit nowhere.
---@realm client
---@param material IMaterial The surface material.
---@param definition table The shader definition being drawn through.
---@param target ITexture The target the layer was painted into.
function marauth.hud:PrepareBloom(material, definition, target)
    local bloom = self:GetBloomTarget()
    if ( !bloom ) then return end

    self.copyMaterial = self.copyMaterial or Material("pp/copy")
    self.copyMaterial:SetTexture("$basetexture", target)

    local blur = definition.bloom.blur * ScrH() / 1080

    render.PushRenderTarget(bloom)
        render.Clear(0, 0, 0, 0, true, false)

        cam.Start2D()
            render.SetMaterial(self.copyMaterial)
            render.DrawScreenQuad()
        cam.End2D()

        render.BlurRenderTarget(bloom, blur, blur, definition.bloom.passes)
    render.PopRenderTarget()

    material:SetTexture("$texture1", bloom)
end

--- Drops the cached targets and re-points every built material at the new one. Called when the resolution changes; the materials themselves survive, because only the texture they sample has moved.
---@realm client
function marauth.hud:RebuildRenderTarget()
    self.target = nil
    self.bloomTarget = nil

    local target = self:GetRenderTarget()
    if ( !target ) then return end

    for _, material in pairs(self.materials) do
        material:SetTexture("$basetexture", target)
    end
end

--- Resolves how one layer should look this frame, offered to the `AdjustHUDLayer` hook so a schema can override any of it per frame: a failing HUD while a character is wounded, a hologram only while a particular item is equipped.
---@realm client
---@param layer table The layer definition.
---@return table state The reused state table: `definition`, `intensity`, `edgeFade`, `tint`, `params`.
function marauth.hud:ResolveLayer(layer)
    local state = self.state

    state.layer = layer
    state.definition = self:GetShader(layer.shader)
    state.intensity = layer.intensity
    state.edgeFade = layer.edgeFade
    state.tint = layer.tint
    state.params = layer.params

    hook.Run("AdjustHUDLayer", layer, state)

    if ( isstring(state.definition) ) then
        state.definition = self:GetShader(state.definition)
    end

    return state
end

-- The constants last written to each surface material, keyed by the material, so a constant that already holds the value about to be written is left alone. Only the time constant changes frame to frame; the rest move on resize or when a definition changes.
local constantCache = setmetatable({}, { __mode = "k" })

--- Writes one shader constant unless the material already holds that value.
---@realm client
---@param material IMaterial The surface material.
---@param cache table The constants last written to `material`, keyed by variable name.
---@param name string The material variable, such as `$c0_x`.
---@param value number The value to write.
local function setConstant(material, cache, name, value)
    if ( cache[name] == value ) then return end

    cache[name] = value
    material:SetFloat(name, value)
end

--- Writes the sixteen shader constants for this layer. The layout is documented at the top of `tools/shaders/marauth_hud_common.hlsl`, and every shader reads it through the named defines there rather than by register.
---@realm client
---@param material IMaterial The surface material.
---@param definition table The shader definition being drawn through.
---@param state table The resolved state from `:ResolveLayer`.
function marauth.hud:ApplyConstants(material, definition, state)
    local scrW, scrH = ScrW(), ScrH()
    local intensity = state.intensity
    local cache = constantCache[material]

    if ( !cache ) then
        cache = {}
        constantCache[material] = cache
    end

    setConstant(material, cache, "$c0_x", definition.curvature * intensity)
    setConstant(material, cache, "$c0_y", scrW / scrH)
    setConstant(material, cache, "$c0_z", state.edgeFade)
    setConstant(material, cache, "$c0_w", RealTime() % TIME_WRAP)

    local tint = state.tint
    local tintR, tintG, tintB, tintA = 1, 1, 1, 1
    if ( tint ) then
        tintR, tintG, tintB, tintA = tint.r / 255, tint.g / 255, tint.b / 255, ( tint.a or 255 ) / 255
    end

    setConstant(material, cache, "$c1_x", tintR)
    setConstant(material, cache, "$c1_y", tintG)
    setConstant(material, cache, "$c1_z", tintB)
    setConstant(material, cache, "$c1_w", tintA)

    local a, b, c, d, e
    local params = state.params
    if ( istable(params) ) then
        a, b, c, d, e = params[1], params[2], params[3], params[4], params[5]
    elseif ( isfunction(definition.GetParams) ) then
        a, b, c, d, e = definition:GetParams(intensity)
    elseif ( istable(definition.params) ) then
        local defaults = definition.params
        a, b, c, d, e = defaults[1], defaults[2], defaults[3], defaults[4], defaults[5]
    end

    setConstant(material, cache, "$c2_x", 1 / scrW)
    setConstant(material, cache, "$c2_y", 1 / scrH)
    setConstant(material, cache, "$c2_z", intensity)
    setConstant(material, cache, "$c2_w", a or 0)

    setConstant(material, cache, "$c3_x", b or 0)
    setConstant(material, cache, "$c3_y", c or 0)
    setConstant(material, cache, "$c3_z", d or 0)
    setConstant(material, cache, "$c3_w", e or 0)
end

--- Returns the point on a layer's surface that shows at a screen position, so a painter on a curved layer can tell what the cursor is really over. This is the curve shader's own mapping (`CurveUV` in `tools/shaders/marauth_hud_common.hlsl`), using the curvature the layer was last drawn with. A layer that is flat, unshaded, unknown, or bent by a shader other than `curve` and `barrel` returns the position unchanged.
---@realm client
---@param id string The layer id.
---@param x number Screen x.
---@param y number Screen y.
---@return number x Layer x.
---@return number y Layer y.
function marauth.hud:ScreenToLayer(id, x, y)
    local layer = self:GetLayer(id)
    local curvature = layer and layer.surfaceCurvature or 0
    if ( curvature == 0 ) then return x, y end

    local width, height = ScrW(), ScrH()
    local aspectSquared = ( width / height ) ^ 2
    local bendX = curvature / ( 1 + aspectSquared )
    local bendY = curvature * aspectSquared / ( 1 + aspectSquared )
    local fit = 1 + math.min(bendX, bendY, 0)
    local pointX, pointY = x / width * 2 - 1, y / height * 2 - 1
    local warpedX = pointX * ( 1 + bendX * pointY * pointY ) / fit
    local warpedY = pointY * ( 1 + bendY * pointX * pointX ) / fit

    return ( warpedX * 0.5 + 0.5 ) * width, ( warpedY * 0.5 + 0.5 ) * height
end

--- Draws one layer: paints everything listening on its event into the offscreen target, then blits that target back to the screen through its shader. Falls through to painting straight to the screen whenever there is nothing to route through, so an unshaded layer, a missing shader and a target the engine would not allocate all cost nothing and lose nothing.
---
--- The event is run protected. A painter that errors mid-layer would otherwise leave the render target pushed for the rest of the frame, which turns one bad HUD element into a screen that renders nothing at all.
---@realm client
---@param layer table The layer definition to draw.
function marauth.hud:RenderLayer(layer)
    if ( isfunction(layer.enabled) and !layer.enabled(layer) ) then return end

    local state = self:ResolveLayer(layer)
    local definition = state.definition
    local bShaded = definition != nil and definition.pixshader != nil and ( state.intensity > 0 or state.edgeFade > 0 or state.tint != nil )

    if ( bShaded and !self.bEffects ) then
        bShaded = false
    end

    layer.surfaceCurvature = 0

    if ( !bShaded ) then
        hook.Run(layer.event)
        return
    end

    local material = self:GetMaterial(definition)
    local target = material and self:GetRenderTarget()

    if ( !target ) then
        hook.Run(layer.event)
        return
    end

    if ( definition.pixshader == CURVE_PIXSHADER ) then layer.surfaceCurvature = definition.curvature * state.intensity end

    self.bRendering = true

    render.PushRenderTarget(target)
        render.Clear(0, 0, 0, 0, true, false)

        cam.Start2D()
            ProtectedCall(hook.Run, layer.event)
        cam.End2D()
    render.PopRenderTarget()

    self.bRendering = false

    if ( definition.bloom ) then self:PrepareBloom(material, definition, target) end

    self:ApplyConstants(material, definition, state)

    render.SetMaterial(material)
    render.DrawScreenQuad()
end

--- Draws every layer registered to one pass, in order. Called twice a frame from the framework's own hooks: once above the world and once above all VGUI.
---@realm client
---@param pass string `MARAUTH_HUD_PASS_HUD` or `MARAUTH_HUD_PASS_OVERLAY`.
function marauth.hud:RenderPass(pass)
    if ( self.bRendering ) then return end

    local ids = self.passes[pass]
    if ( !ids ) then return end

    self.bEffects = marauth.option:Get("hud.effects", true)

    for i = 1, #ids do
        local layer = self.layers[ids[i]]
        if ( layer ) then
            self:RenderLayer(layer)
        end
    end
end

hook.Add("OnScreenSizeChanged", "marauth.hud.resize", function()
    marauth.hud:RebuildRenderTarget()
end)
