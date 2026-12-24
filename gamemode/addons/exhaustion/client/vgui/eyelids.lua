--- Puts the eyes on screen through the eyelid shader. A client whose Workshop content predates the current shader draws through the first one, and a client with neither gets plain black lids from stock gradients, so tiredness never goes missing along with the shader.
---@realm client

local EXHAUSTION = marauth.exhaustion

-- Keys the material is built from. Same blit setup as the HUD surface: `$vertextransform` for a fullscreen `render.DrawScreenQuad`, `$ignorez` to skip the depth test, and the linear pair so the frame comes back in the colours it went in.
local MATERIAL_TEMPLATE = {
    ["$basetexture"] = "_rt_FullFrameFB",
    ["$ignorez"] = "1",
    ["$vertextransform"] = "1",
    ["$linearwrite"] = "1",
    ["$linearread_basetexture"] = "1",
    ["$linearread_texture1"] = "1",
}

-- Fraction of the screen each of the two tired eyes sits away from centre at full separation, and the focus softness at full blur.
local MAX_SEPARATION = 0.0075
local MAX_SOFTNESS = 0.0032

-- How much colour drains and how far the edges close in at full fatigue.
local MAX_DRAIN = 0.62
local MAX_TUNNEL = 0.8

-- Colour of light through an eyelid for each look, and how bright the lid gets. Blood red with the vessels; a warmer amber without them, so the soft look reads as light rather than flesh. The floor is what a closed eye sees with no light at all, which is very nearly nothing.
local LID_COLOR_VESSELS = Vector(1, 0.21, 0.09)
local LID_COLOR_GLOW = Vector(1, 0.43, 0.2)
local LID_FLOOR = 0.012
local LID_GAIN = 0.27

-- How far the retina moves as the eye turns.
local RETINA_TRAVEL = 0.03

-- Seconds of smoothing on the light at the eye, so walking past a lamp is a slow change behind the lids and not a flicker.
local LIGHT_RESPONSE = 3

-- How fast the eye shape and the look morph when the player changes them, per second.
local SETTING_RESPONSE = 2

--- Builds the eyelid material the first time it is needed from the newest compiled shader the client has mounted. Remembered in `eyelids`, with `material` false when neither shader is there.
---@realm client
---@return IMaterial|nil material
---@return boolean bLegacy True when drawing through the first shader, which takes the old constants.
function EXHAUSTION:GetMaterial()
    local eyelids = self.eyelids
    if ( eyelids ) then return eyelids.material or nil, eyelids.bLegacy end

    local pixshader = MARAUTH_EXHAUSTION_SHADER
    if ( !marauth.hud:IsShaderAvailable(pixshader) ) then
        pixshader = MARAUTH_EXHAUSTION_SHADER_LEGACY
    end

    if ( !marauth.hud:IsShaderAvailable(pixshader) ) then
        self.eyelids = { material = false }
        return nil
    end

    local keyValues = table.Copy(MATERIAL_TEMPLATE)
    keyValues["$pixshader"] = pixshader

    local material = CreateMaterial("marauth_exhaustion_" .. pixshader, "screenspace_general", keyValues)
    local retina = Material(MARAUTH_EXHAUSTION_RETINA, "smooth noclamp")

    material:SetTexture("$texture1", retina:IsError() and "vgui/black" or retina:GetTexture("$basetexture"))
    self.eyelids = { material = material, bLegacy = pixshader == MARAUTH_EXHAUSTION_SHADER_LEGACY }

    return material, self.eyelids.bLegacy
end

--- Eases the eye shape and the eyelid look toward the player's settings, so changing either morphs rather than snaps. `vessels` is how much of the blood vessels show, and `lit` how much light comes through the lids at all, which plain black takes to nothing.
---@realm client
---@param dt number
function EXHAUSTION:UpdateLook(dt)
    local eyes = self.eyes
    local look = marauth.option:Get("exhaustion.lidLook", "vessels")
    local shape = marauth.option:Get("exhaustion.eyeShape", "one") == "two" and 1 or 0
    local vessels = look == "vessels" and 1 or 0
    local lit = look == "black" and 0 or 1

    eyes.shape = math.Approach(eyes.shape or shape, shape, dt * SETTING_RESPONSE)
    eyes.vessels = math.Approach(eyes.vessels or vessels, vessels, dt * SETTING_RESPONSE)
    eyes.lit = math.Approach(eyes.lit or lit, lit, dt * SETTING_RESPONSE)
end

--- Reads how bright it is where the eyes are, as a smoothed 0-1 brightness.
---@realm client
---@param dt number
---@return number brightness
function EXHAUSTION:SampleLight(dt)
    local eyes = self.eyes
    local color = render.GetLightColor(EyePos())
    local brightness = math.min(( color.x * 0.3 + color.y * 0.59 + color.z * 0.11 ) * 2, 1) ^ 0.6

    eyes.light = Lerp(1 - math.exp(-dt * LIGHT_RESPONSE), eyes.light or brightness, brightness)

    return eyes.light
end

--- Writes this frame's eyes into the shader. The first shader takes the lower lid in `c0.y` and a tilt in `c3.w`, where the current one works both out itself and takes the eye shape and the vessels instead.
---@realm client
---@param material IMaterial
---@param bLegacy boolean
function EXHAUSTION:ApplyConstants(material, bLegacy)
    local eyes = self.eyes
    local channels = eyes.channels
    local fatigue = eyes.fatigue
    local lid = channels.lid
    local angles = EyeAngles()
    local now = RealTime()
    local dt = RealFrameTime()

    self:UpdateLook(dt)

    local vessels = bLegacy and 1 or eyes.vessels
    local glow = ( LID_FLOOR + self:SampleLight(dt) * LID_GAIN ) * ( 1 - channels.dark ) * eyes.lit

    material:SetFloat("$c0_x", lid)
    material:SetFloat("$c0_y", bLegacy and lid * lid * lid or eyes.shape)
    material:SetFloat("$c0_z", ScrW() / ScrH())
    material:SetFloat("$c0_w", now % 1000)

    material:SetFloat("$c1_x", math.min(channels.double, 1.6) * MAX_SEPARATION)
    material:SetFloat("$c1_y", math.min(channels.blur + channels.tears, 1.6) * MAX_SOFTNESS)
    material:SetFloat("$c1_z", fatigue * MAX_DRAIN)
    material:SetFloat("$c1_w", fatigue * fatigue * MAX_TUNNEL)

    material:SetFloat("$c2_x", Lerp(vessels, LID_COLOR_GLOW.x, LID_COLOR_VESSELS.x) * glow)
    material:SetFloat("$c2_y", Lerp(vessels, LID_COLOR_GLOW.y, LID_COLOR_VESSELS.y) * glow)
    material:SetFloat("$c2_z", Lerp(vessels, LID_COLOR_GLOW.z, LID_COLOR_VESSELS.z) * glow)
    material:SetFloat("$c2_w", channels.tears)

    material:SetFloat("$c3_x", math.sin(math.rad(angles.y)) * RETINA_TRAVEL + math.sin(now * 0.13) * 0.006)
    material:SetFloat("$c3_y", math.sin(math.rad(angles.p)) * RETINA_TRAVEL + math.sin(now * 0.17) * 0.006)
    material:SetFloat("$c3_z", eyes.pulse)
    material:SetFloat("$c3_w", bLegacy and math.sin(now * 0.23) * lid * 0.05 or vessels)
end

--- Plain black lids for a client without the shader.
---@realm client
---@param lid number
function EXHAUSTION:DrawFallback(lid)
    local scrW, scrH = ScrW(), ScrH()
    local height = scrH * 0.55 * lid
    local soft = scrH * 0.14

    self.fallbackUp = self.fallbackUp or Material("vgui/gradient-u")
    self.fallbackDown = self.fallbackDown or Material("vgui/gradient-d")

    cam.Start2D()
        surface.SetDrawColor(0, 0, 0, 255)
        surface.DrawRect(0, 0, scrW, height - soft + 2)
        surface.DrawRect(0, scrH - height + soft - 2, scrW, height)

        surface.SetMaterial(self.fallbackUp)
        surface.DrawTexturedRect(0, height - soft, scrW, soft)

        surface.SetMaterial(self.fallbackDown)
        surface.DrawTexturedRect(0, scrH - height, scrW, soft)
    cam.End2D()
end

--- Draws the eyes over the finished frame. Skipped outright for a rested player, who pays nothing for any of this.
---@realm client
function EXHAUSTION:Render()
    local eyes = self.eyes
    if ( !eyes.bActive ) then return end

    local channels = eyes.channels
    if ( eyes.fatigue <= 0 and channels.lid < 0.002 and channels.tears < 0.002 and channels.double < 0.002 and channels.blur < 0.002 ) then return end

    local material, bLegacy = self:GetMaterial()
    if ( !material ) then
        if ( channels.lid > 0.01 ) then self:DrawFallback(channels.lid) end
        return
    end

    self:ApplyConstants(material, bLegacy)

    render.UpdateScreenEffectTexture()
    render.SetMaterial(material)
    render.DrawScreenQuad()
end
