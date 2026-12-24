--- The stamina bar: a three-slice track at the bottom of the screen with the fill drawn over it, eased every frame toward the level extrapolated from the server's anchor. It grows in as soon as the meter leaves full and lingers a moment once it refills, trails a ghost of what was just spent, shakes and flushes red when the player winds themselves, and throws off a soft pulse when they get their breath back.
---@realm client

marauth.stamina.hud = marauth.stamina.hud or {
    fraction = 1,
    trail = 1,
    alpha = 0,
    exhaust = 0,
    flash = 0,
    shake = 0,
    lastActive = 0,
    bWasExhausted = false,
}

local hud = marauth.stamina.hud

-- Left cap, stretched centre and right cap of the empty track and of the fill drawn over it.
local TRACK_MATERIALS = { "marauth/hud/stamina/track_left.png", "marauth/hud/stamina/track_center.png", "marauth/hud/stamina/track_right.png" }
local FILL_MATERIALS = { "marauth/hud/stamina/fill_left.png", "marauth/hud/stamina/fill_center.png", "marauth/hud/stamina/fill_right.png" }

-- Tints used in place of the art when a bar material fails to load, multiplied with the live tint so a winded fill still reads red.
local FALLBACK_TRACK = MARAUTH_COLOR_BLACK_60
local FALLBACK_FILL = MARAUTH_COLOR_WHITE_70

-- Bar geometry in `ScreenScale` units: width, height and the gap left below it.
local BAR_WIDTH = 95
local BAR_HEIGHT = 4.5
local BAR_BOTTOM = 9

-- Width the bar grows in from, as a fraction of its full width, while fading in.
local SCALE_HIDDEN = 0.9

-- Easing rates, per second, for the fill, the spent-stamina ghost, the fade in and out, and the winded tint.
local FRACTION_SPEED = 10
local TRAIL_SPEED = 1.5
local FADE_IN_SPEED = 8
local FADE_OUT_SPEED = 3
local EXHAUST_SPEED = 6

-- Seconds the bar stays up after the meter refills.
local LINGER = 1.5

-- Opacity of the spent-stamina ghost relative to the fill.
local TRAIL_ALPHA = 0.35

-- Breathing pulse on a winded fill: angular speed and how far the opacity dips.
local PULSE_SPEED = 5
local PULSE_DEPTH = 0.35

-- Recovery pulse: how fast it fades, how far it spreads (`ScreenScale` units) and its peak opacity.
local FLASH_DECAY = 2.5
local FLASH_SPREAD = 3
local FLASH_ALPHA = 0.3

-- Winded shake: how fast it settles, its frequency and its amplitude in `ScreenScale` units.
local SHAKE_DECAY = 3
local SHAKE_FREQUENCY = 55
local SHAKE_AMPLITUDE = 1.5

local trackColor = Color(255, 255, 255)
local fillColor = Color(255, 255, 255)
local fallbackColor = Color(255, 255, 255)

--- Frame-rate independent exponential approach of `current` toward `target`.
---@param current number
---@param target number
---@param speed number Rate per second.
---@return number value
local function Ease(current, target, speed)
    return Lerp(1 - math.exp(-FrameTime() * speed), current, target)
end

--- Draws a horizontal three-slice strip: left cap, stretched centre, right cap. Cap width follows the art's aspect ratio. A strip narrower than its two caps crops each cap from its inner edge, so both rounded ends survive at any width. Falls back to a rounded box when any slice is missing.
---@param paths table Material paths `{ left, centre, right }`.
---@param x number
---@param y number
---@param width number
---@param height number
---@param color Color Tint multiplied into the art.
---@param fallback Color Tint the rounded box uses in place of the art.
local function DrawStrip(paths, x, y, width, height, color, fallback)
    width = math.floor(width + 0.5)
    if ( width < 1 ) then return end

    local left = marauth.ui:GetMaterial(paths[1])
    local center = marauth.ui:GetMaterial(paths[2])
    local right = marauth.ui:GetMaterial(paths[3])

    if ( left:IsError() or center:IsError() or right:IsError() ) then
        fallbackColor.r = color.r * fallback.r / 255
        fallbackColor.g = color.g * fallback.g / 255
        fallbackColor.b = color.b * fallback.b / 255
        fallbackColor.a = color.a * fallback.a / 255

        marauth.render.Draw(height * 0.5, x, y, width, height, fallbackColor)
        return
    end

    local cap = math.floor(height * left:Width() / math.max(1, left:Height()) + 0.5)

    surface.SetDrawColor(color)

    if ( width < cap * 2 ) then
        local half = math.floor(width * 0.5)
        local u = half / math.max(1, cap)

        surface.SetMaterial(left)
        surface.DrawTexturedRectUV(x, y, half, height, 0, 0, u, 1)

        surface.SetMaterial(right)
        surface.DrawTexturedRectUV(x + half, y, width - half, height, 1 - u, 0, 1, 1)
        return
    end

    marauth.render.DrawMaterial(0, x, y, cap, height, color, left)
    marauth.render.DrawMaterial(0, x + cap, y, width - cap * 2, height, color, center)
    marauth.render.DrawMaterial(0, x + width - cap, y, cap, height, color, right)
end

--- Whether the bar may show this frame. Hidden with the rest of the HUD, behind a camera, for players stamina does not apply to, and when a schema answers `HUDShouldDraw("MarauthStamina")` with false.
---@realm client
---@param client Player
---@return boolean bVisible
function hud:ShouldDraw(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( marauth.stamina:IsIgnored(client) ) then return false end
    if ( hook.Run("ShouldDrawMarauthHUD") == false ) then return false end
    if ( client:IsUsingCamera() ) then return false end

    return hook.Run("HUDShouldDraw", "MarauthStamina") != false
end

--- Advances every animated value one frame. The level is only read while the bar may show, so a hidden bar keeps its last state and picks up from there rather than snapping.
---@realm client
---@param client Player
function hud:Update(client)
    local now = CurTime()
    local bVisible = self:ShouldDraw(client)

    if ( bVisible ) then
        local target = marauth.stamina:GetFraction(client)
        local bExhausted = marauth.stamina:IsExhausted(client)

        self.fraction = Ease(self.fraction, target, FRACTION_SPEED)
        self.exhaust = Ease(self.exhaust, bExhausted and 1 or 0, EXHAUST_SPEED)

        if ( bExhausted and !self.bWasExhausted ) then
            self.shake = 1
        elseif ( !bExhausted and self.bWasExhausted ) then
            self.flash = 1
        end

        self.bWasExhausted = bExhausted

        if ( target < 0.999 or bExhausted ) then
            self.lastActive = now
        end
    end

    local bShown = bVisible and now - self.lastActive < LINGER

    self.alpha = Ease(self.alpha, bShown and 1 or 0, bShown and FADE_IN_SPEED or FADE_OUT_SPEED)
    self.flash = math.Approach(self.flash, 0, FrameTime() * FLASH_DECAY)
    self.shake = math.Approach(self.shake, 0, FrameTime() * SHAKE_DECAY)
end

--- Draws the bar: track, spent-stamina ghost, fill, then the recovery pulse on top.
---@realm client
function hud:Paint()
    self:Update(marauth.client)
    if ( self.alpha < 0.005 ) then return end

    local now = CurTime()
    local opacity = 255 * self.alpha
    local grow = math.ease.OutCubic(math.Clamp(self.alpha, 0, 1))

    local width = math.floor(ScreenScale(BAR_WIDTH) * Lerp(grow, SCALE_HIDDEN, 1))
    local height = math.floor(ScreenScale(BAR_HEIGHT))
    local shake = math.sin(now * SHAKE_FREQUENCY) * ScreenScale(SHAKE_AMPLITUDE) * self.shake * self.shake
    local x = math.floor(ScrW() * 0.5 - width * 0.5 + shake)
    local y = math.floor(ScrH() - ScreenScale(BAR_BOTTOM) - height)

    trackColor.r, trackColor.g, trackColor.b = MARAUTH_COLOR_STAMINA_TRACK.r, MARAUTH_COLOR_STAMINA_TRACK.g, MARAUTH_COLOR_STAMINA_TRACK.b
    trackColor.a = opacity
    if ( trackColor.a > 0 ) then
        DrawStrip(TRACK_MATERIALS, x, y, width, height, trackColor, FALLBACK_TRACK)
    end

    local pulse = 1 - PULSE_DEPTH * self.exhaust * ( 0.5 + 0.5 * math.sin(now * PULSE_SPEED) )
    fillColor.r = Lerp(self.exhaust, MARAUTH_COLOR_STAMINA.r, MARAUTH_COLOR_STAMINA_EXHAUSTED.r)
    fillColor.g = Lerp(self.exhaust, MARAUTH_COLOR_STAMINA.g, MARAUTH_COLOR_STAMINA_EXHAUSTED.g)
    fillColor.b = Lerp(self.exhaust, MARAUTH_COLOR_STAMINA.b, MARAUTH_COLOR_STAMINA_EXHAUSTED.b)

    fillColor.a = opacity * pulse
    if ( fillColor.a > 0 ) then
        DrawStrip(FILL_MATERIALS, x, y, width * self.fraction, height, fillColor, FALLBACK_FILL)
    end

    if ( self.flash <= 0 ) then return end

    local spread = ScreenScale(FLASH_SPREAD) * math.ease.OutQuad(1 - self.flash)
    fillColor.a = opacity * FLASH_ALPHA * self.flash

    if ( fillColor.a > 0 ) then
        DrawStrip(FILL_MATERIALS, x - spread, y - spread * 0.5, width + spread * 2, height + spread, fillColor, FALLBACK_FILL)
    end
end

hook.Add("HUDPaintShaded", "marauth.stamina.hud", function()
    marauth.stamina.hud:Paint()
end)
