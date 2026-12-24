local ADDON = ADDON

--- Advances the blur ramp toward its target, full intensity while impaired, zero otherwise, and returns the current value. Framerate-independent: a full ramp spans `marauth.eyesight.blurFadeTime` seconds regardless of FPS.
---@realm client
---@return number intensity Current blur intensity in [0, blurIntensity].
local function updateBlur()
    local eyesight = marauth.eyesight
    local target = eyesight:IsImpaired(marauth.client) and eyesight.blurIntensity or 0

    local fadeTime = eyesight.blurFadeTime
    local step = ( isnumber(fadeTime) and fadeTime > 0 ) and ( FrameTime() * eyesight.blurIntensity / fadeTime ) or eyesight.blurIntensity

    eyesight.state.blur = math.Approach(eyesight.state.blur or 0, target, step)

    return eyesight.state.blur
end

--- Draws the corrective-eyewear vision blur over the world each frame. Auto-bound by the addon loader as a `HUDPaintBackground` hook, so the blur sits over the 3D scene but under the HUD, keeping interface text readable. Skips the RNDX render-target work entirely once the ramp has settled to zero.
---@realm client
function ADDON:HUDPaintBackground()
    local intensity = updateBlur()
    if ( intensity <= 0.01 ) then return end

    marauth.render().Rect(0, 0, ScrW(), ScrH()):Blur(intensity):Draw()
end
