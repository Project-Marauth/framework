local ADDON = ADDON

-- Ramped effect state. Kept on the namespace rather than as a file local so a live reload does not snap a downed player's screen back to clear.
marauth.nearDeath.effect = marauth.nearDeath.effect or { intensity = 0 }

-- Seconds the overlay takes to ramp fully in or out.
local EFFECT_FADE = 0.75

-- Reused every frame; `DrawColorModify` only reads it.
local COLOR_MODIFY = {
    ["$pp_colour_addr"] = 0,
    ["$pp_colour_addg"] = 0,
    ["$pp_colour_addb"] = 0,
    ["$pp_colour_mulr"] = 0,
    ["$pp_colour_mulg"] = 0,
    ["$pp_colour_mulb"] = 0,
    ["$pp_colour_brightness"] = 0,
    ["$pp_colour_contrast"] = 1,
    ["$pp_colour_colour"] = 1,
}

--- Advances the effect ramp at most once per frame and returns its current value. Frame-stamped because two separate draw hooks read it and neither is guaranteed to run (the colour grade is behind a client option), and framerate-independent so the fade spans `EFFECT_FADE` seconds regardless of FPS.
---@realm client
---@return number intensity Ramp position in [0, 1].
local function updateRamp()
    local effect = marauth.nearDeath.effect

    local frame = FrameNumber()
    if ( effect.frame != frame ) then
        effect.frame = frame

        local state = marauth.nearDeath:GetState(marauth.client)
        local bActive = state != MARAUTH_NEARDEATH_STATE_NONE or marauth.nearDeath:IsUnconscious(marauth.client)
        if ( bActive ) then effect.state = state end
        local target = bActive and 1 or 0
        effect.intensity = math.Approach(effect.intensity or 0, target, FrameTime() / EFFECT_FADE)
    end

    return effect.intensity
end

--- The word, colour and supporting copy for the state the local player is in.
---@realm client
---@param state number A `MARAUTH_NEARDEATH_STATE_*` value.
---@return string title
---@return Color color
---@return string body
local function resolveCopy(state)
    if ( state == MARAUTH_NEARDEATH_STATE_NONE ) then
        return marauth.language:Get("neardeath.title.unconscious"), MARAUTH_COLOR_GRAY_LIGHT
    end

    if ( state == MARAUTH_NEARDEATH_STATE_DECEASED ) then
        return marauth.language:Get("neardeath.title.deceased"), MARAUTH_COLOR_GRAY_LIGHT, marauth.language:Get("neardeath.body.deceased")
    end

    if ( state == MARAUTH_NEARDEATH_STATE_STABILISED ) then
        if ( marauth.nearDeath:GetRecoveryRemaining(marauth.client) != nil ) then
            return marauth.language:Get("neardeath.title.neardeath"), MARAUTH_COLOR_BLOOD, marauth.language:Get("neardeath.body.stabilised.decay")
        end

        return marauth.language:Get("neardeath.title.neardeath"), MARAUTH_COLOR_BLOOD, marauth.language:Get("neardeath.body.stabilised")
    end

    return marauth.language:Get("neardeath.title.neardeath"), MARAUTH_COLOR_BLOOD, marauth.language:Get("neardeath.body.bleeding")
end

--- Whether the overlay darkens and grades the world behind its text. `ShouldDrawNearDeathBackdrop(client)` returning false keeps the title and countdown over whatever else owns the screen.
---@realm client
---@return boolean bBackdrop
local function drawsBackdrop()
    return hook.Run("ShouldDrawNearDeathBackdrop", marauth.client) != false
end

--- Draws text with the drop shadow the rest of the overlay uses.
---@realm client
---@param text string
---@param font string
---@param x number
---@param y number
---@param color Color
local function drawShadowed(text, font, x, y, color)
    local offset = ScreenScale(1.5)

    draw.SimpleText(text, font, x + offset, y + offset, MARAUTH_COLOR_BLACK_80, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(text, font, x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Desaturates the world while the local player is down or dead. Registered as the addon's own hook rather than written into `MARAUTH_COLOR_MODIFIER`, which `GM:RenderScreenspaceEffects` rewrites every frame; `DrawColorModify` composes, so the framework's pass and this one both land.
---@realm client
function ADDON:RenderScreenspaceEffects()
    local intensity = updateRamp()
    if ( intensity <= 0.01 ) then return end
    if ( !marauth.option:Get("neardeath.effects", true) or !drawsBackdrop() ) then return end

    local floor = marauth.nearDeath:IsDeceased(marauth.client) and 0 or 0.1

    COLOR_MODIFY["$pp_colour_colour"] = Lerp(intensity, 1, floor)
    COLOR_MODIFY["$pp_colour_contrast"] = Lerp(intensity, 1, 1.25)
    COLOR_MODIFY["$pp_colour_brightness"] = Lerp(intensity, 0, -0.02)

    DrawColorModify(COLOR_MODIFY)
    DrawMotionBlur(0.15, 0.75 * intensity, 0.01)
end

--- Paints the near-death overlay. Deliberately `HUDPaint` rather than `HUDPaintBackground`: addon hooks run ahead of the `GM:` method for the same event, so painting in the background pass would put this underneath the framework's own vignette. It is equally deliberately not `PostRenderVGUI`, which paints above Derma and would bury the chatbox, which a casualty needs more than anything else on screen.
---@realm client
function ADDON:HUDPaint()
    local intensity = updateRamp()
    if ( intensity <= 0.01 ) then return end

    local scrW, scrH = ScrW(), ScrH()

    if ( drawsBackdrop() ) then
        if ( marauth.option:Get("neardeath.effects", true) ) then
            marauth.render().Rect(0, 0, scrW, scrH):Blur(4 * intensity):Draw()
        end

        marauth.render.DrawMaterial(0, 0, 0, scrW, scrH, ColorAlpha(MARAUTH_COLOR_BLACK, 220 * intensity), marauth.ui.backdrops.background)
        marauth.render.DrawMaterial(0, 0, 0, scrW, scrH, ColorAlpha(MARAUTH_COLOR_BLACK, 220 * intensity), MARAUTH_MATERIAL_VIGNETTE)
    end

    local state = marauth.nearDeath.effect.state or MARAUTH_NEARDEATH_STATE_NONE
    local title, color, body = resolveCopy(state)
    local alpha = 255 * intensity

    local centerX = scrW * 0.5
    local titleY = scrH * 0.5

    drawShadowed(title, "marauth.neardeath.title", centerX, titleY, ColorAlpha(color, alpha))

    if ( state == MARAUTH_NEARDEATH_STATE_NONE ) then
        local remaining = marauth.ragdoll:GetTimeRemaining(marauth.client)
        if ( remaining != nil ) then
            drawShadowed(marauth.nearDeath:FormatRemaining(remaining), "marauth.neardeath.subtitle", centerX, titleY + ScreenScale(22), ColorAlpha(MARAUTH_COLOR_GRAY_LIGHT, alpha * 0.85))
        end

        return
    end

    local remaining = marauth.nearDeath:GetTimeRemaining(marauth.client)
    local subtitle = marauth.nearDeath:FormatRemaining(remaining)
    if ( state == MARAUTH_NEARDEATH_STATE_STABILISED and MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY <= 0 ) then
        subtitle = marauth.language:Get("neardeath.subtitle.stabilised", marauth.nearDeath:FormatRemaining(marauth.nearDeath:GetRecoveryRemaining(marauth.client) or remaining))
    end

    drawShadowed(subtitle, "marauth.neardeath.subtitle", centerX, titleY + ScreenScale(22), ColorAlpha(MARAUTH_COLOR_GRAY_LIGHT, alpha * 0.85))
    drawShadowed(body, "marauth.neardeath.warning", centerX, scrH - ScreenScale(16), ColorAlpha(MARAUTH_COLOR_WHITE, alpha * 0.4))

    if ( isstring(MARAUTH_CONFIG_NEARDEATH_DISCONNECT_WARNING) and MARAUTH_CONFIG_NEARDEATH_DISCONNECT_WARNING != "" ) then
        drawShadowed(marauth.language:Translate(MARAUTH_CONFIG_NEARDEATH_DISCONNECT_WARNING), "marauth.neardeath.warning", centerX, scrH - ScreenScale(8), ColorAlpha(MARAUTH_COLOR_WHITE, alpha * 0.3))
    end
end
