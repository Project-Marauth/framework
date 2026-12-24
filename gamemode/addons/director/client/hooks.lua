local ADDON = ADDON

-- HUD elements that the director additionally hides while a cutscene is active. Combined with `MARAUTH_HUD_DISABLED_ELEMENTS` from the base framework. Editor panels are Derma: not affected by HUDShouldDraw.
local DIRECTOR_HUD_HIDE = {
    ["CHudHistoryResource"] = true,
    ["CHudHealth"]          = true,
    ["CHudBattery"]         = true,
    ["CHudAmmo"]            = true,
    ["CHudSecondaryAmmo"]   = true,
    ["CHudCrosshair"]       = true,
    ["CHudChat"]            = true,
    ["CHudWeaponSelection"] = true,
    ["CHudSquadStatus"]     = true,
    ["CHudPoisonDamageIndicator"] = true,
    ["CHudDamageIndicator"] = true,
    ["CHudVoiceStatus"]     = true,
}

--- Advances the active cutscene each frame while a cutscene is playing.
---@realm client
function ADDON:Think()
    if ( !marauth.director:IsActive() ) then return end

    marauth.director:Tick()
end

--- Overrides the camera with the active cutscene's sampled view.
---@realm client
---@param client Player The local player.
---@param origin Vector The default view origin.
---@param angles Angle The default view angles.
---@param fov number The default field of view.
---@param znear number The default near clip plane.
---@param zfar number The default far clip plane.
---@return table|nil view The overridden view table, or nil to leave the view unchanged.
function ADDON:CalcView(client, origin, angles, fov, znear, zfar)
    if ( !marauth.director:IsActive() ) then return end

    local cutscene = marauth.director:GetActive()
    if ( !cutscene ) then return end

    local elapsed = marauth.director:GetElapsed()
    local pos, ang, newFov = marauth.director:SampleCamera(cutscene, elapsed, origin, angles, fov)

    return {
        origin     = pos,
        angles     = ang,
        fov        = newFov,
        znear      = znear,
        zfar       = zfar,
        drawviewer = true,
    }
end

--- Hides selected HUD elements while a cutscene that requests it is active.
---@realm client
---@param name string The HUD element name being drawn.
---@return boolean|nil shouldDraw False to suppress the element, nil to leave it unchanged.
function ADDON:HUDShouldDraw(name)
    if ( !marauth.director:IsActive() ) then return end

    local cutscene = marauth.director:GetActive()
    if ( !cutscene or cutscene.bHideHUD == false ) then return end

    if ( DIRECTOR_HUD_HIDE[name] ) then return false end
end

--- Suppresses the replacement weapon selection column alongside the engine element it stands in for. The column is Lua-drawn, so the `CHudWeaponSelection` entry in `DIRECTOR_HUD_HIDE` does not reach it and it has to be vetoed through its own hook.
---@realm client
---@return boolean|nil shouldDraw False to suppress the column, nil to leave it unchanged.
function ADDON:ShouldDrawWeaponSelect()
    if ( !marauth.director:IsActive() ) then return end

    local cutscene = marauth.director:GetActive()
    if ( !cutscene or cutscene.bHideHUD == false ) then return end

    return false
end

--- Draws the active cutscene's overlays, fade, and skip hint.
---@realm client
function ADDON:HUDPaint()
    if ( !marauth.director:IsActive() ) then return end

    local cutscene = marauth.director:GetActive()
    if ( !cutscene ) then return end

    local elapsed = marauth.director:GetElapsed()

    self:DrawOverlays(cutscene, elapsed)
    self:DrawFade(cutscene, elapsed)
    self:DrawSkipHint(cutscene, elapsed)
end

--- Dispatches each active overlay clip to its type-specific draw routine.
---@realm client
---@param cutscene table The active cutscene definition.
---@param t number The elapsed cutscene time in seconds.
function ADDON:DrawOverlays(cutscene, t)
    marauth.director:ForEachActiveOverlay(cutscene, t, function(overlay, progress, elapsedInClip)
        local kind = overlay.type
        if ( kind == "letterbox" ) then
            ADDON:DrawLetterbox(overlay, progress, elapsedInClip)
        elseif ( kind == "text" ) then
            ADDON:DrawText(overlay, progress, elapsedInClip)
        end
    end)
end

--- Returns a 0..1 fade factor that ramps in over `fadeIn` and out over `fadeOut`.
---@realm client
---@param overlay table The overlay clip definition.
---@param elapsedInClip number Seconds elapsed since the clip started.
---@return number alpha The 0..1 fade multiplier.
local function clipAlpha(overlay, elapsedInClip)
    local fadeIn  = overlay.fadeIn  or 0
    local fadeOut = overlay.fadeOut or 0
    local duration = overlay.duration or 0

    if ( fadeIn > 0 and elapsedInClip < fadeIn ) then
        return elapsedInClip / fadeIn
    end

    if ( fadeOut > 0 and elapsedInClip > duration - fadeOut ) then
        local remaining = duration - elapsedInClip
        if ( remaining <= 0 ) then return 0 end

        return remaining / fadeOut
    end

    return 1
end

--- Draws letterbox bars plus any subtitle nodes for a letterbox overlay clip.
---@realm client
---@param overlay table The letterbox overlay clip definition.
---@param progress number The clip's 0..1 normalized progress.
---@param elapsedInClip number Seconds elapsed since the clip started.
function ADDON:DrawLetterbox(overlay, progress, elapsedInClip)
    local alpha = clipAlpha(overlay, elapsedInClip)
    if ( alpha <= 0 ) then return end

    local sw = ScrW()
    local sh = ScrH()

    local topH    = sh * ( overlay.top    or 0.15 ) * alpha
    local bottomH = sh * ( overlay.bottom or 0.15 ) * alpha

    marauth.render.Draw(0, -1, -1, sw + 2, topH + 1, MARAUTH_COLOR_BLACK)
    marauth.render.Draw(0, -1, sh - bottomH, sw + 2, bottomH + 1, MARAUTH_COLOR_BLACK)

    if ( !istable(overlay.nodes) ) then return end

    for i = 1, #overlay.nodes do
        local node = overlay.nodes[i]
        if ( !istable(node) ) then continue end

        local content = node.content
        if ( !isstring(content) or content == "" ) then continue end

        local font  = node.font  or "marauth.director.subtitle"
        local color = node.color or color_white
        local px    = ( node.pos and node.pos[1] or 0.5 ) * sw
        local py    = ( node.pos and node.pos[2] or 0.5 ) * sh
        local ax    = node.alignX or TEXT_ALIGN_LEFT
        local ay    = node.alignY or TEXT_ALIGN_CENTER

        if ( node.style == "typewriter" ) then
            local speed = node.speed or 0.05
            local delay = node.delay or 0
            local visibleSeconds = elapsedInClip - delay
            if ( visibleSeconds < 0 ) then continue end

            local visibleChars = math.floor(visibleSeconds / speed)
            content = string.sub(content, 1, math.max(0, visibleChars))
        end

        local drawColor = Color(color.r, color.g, color.b, ( color.a or 255 ) * alpha)
        draw.SimpleText(content, font, px, py, drawColor, ax, ay)
    end
end

--- Draws a single positioned text overlay clip.
---@realm client
---@param overlay table The text overlay clip definition.
---@param progress number The clip's 0..1 normalized progress.
---@param elapsedInClip number Seconds elapsed since the clip started.
function ADDON:DrawText(overlay, progress, elapsedInClip)
    if ( !isstring(overlay.content) or overlay.content == "" ) then return end

    local alpha = clipAlpha(overlay, elapsedInClip)
    if ( alpha <= 0 ) then return end

    local font = overlay.font or "marauth.director.body"
    local color = overlay.color or color_white
    local sw = ScrW()
    local sh = ScrH()
    local px = ( overlay.pos and overlay.pos[1] or 0.5 ) * sw
    local py = ( overlay.pos and overlay.pos[2] or 0.5 ) * sh
    local ax = overlay.alignX or TEXT_ALIGN_CENTER
    local ay = overlay.alignY or TEXT_ALIGN_CENTER

    local drawColor = Color(color.r, color.g, color.b, ( color.a or 255 ) * alpha)
    draw.SimpleText(overlay.content, font, px, py, drawColor, ax, ay)
end

--- Draws the cutscene's sampled full-screen fade color for the current time.
---@realm client
---@param cutscene table The active cutscene definition.
---@param t number The elapsed cutscene time in seconds.
function ADDON:DrawFade(cutscene, t)
    local color = marauth.director:SampleFade(cutscene, t)
    if ( !color or ( color.a or 0 ) <= 0 ) then return end

    marauth.render().Rect(-1, -1, ScrW() + 2, ScrH() + 2):Color(color.r, color.g, color.b, color.a):Draw()
end

--- Draws the "hold to skip" hint, fading it in at the start and out at the end.
---@realm client
---@param cutscene table The active cutscene definition.
---@param t number The elapsed cutscene time in seconds.
function ADDON:DrawSkipHint(cutscene, t)
    if ( cutscene.skippable == false ) then return end

    local duration = cutscene.duration or 0
    local alpha = 255
    if ( t < 1 ) then alpha = 255 * t end
    if ( duration > 0 and t > duration - 1 ) then alpha = 255 * math.max(0, duration - t) end

    if ( alpha <= 0 ) then return end

    local key = MARAUTH_DIRECTOR_SKIP_KEY or KEY_SPACE
    local label = marauth.language:Get("director.skip.hint", string.upper(input.GetKeyName(key) or "SPACE"))
    draw.SimpleText(label, "marauth.director.body", ScrW() - 24, ScrH() - 24,
        Color(255, 255, 255, alpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
end

--- Commits an armed capture on the capture key, or requests a skip on the skip key.
---@realm client
---@param client Player The local player.
---@param button number The pressed button/key enum.
function ADDON:PlayerButtonDown(client, button)
    if ( marauth.director.capture and marauth.director.capture.bArmed
         and button == ( MARAUTH_DIRECTOR_CAPTURE_KEY or KEY_F4 ) ) then
        RunConsoleCommand("marauth_director_capture_finish")
        return
    end

    if ( !marauth.director:IsActive() ) then return end
    if ( button != ( MARAUTH_DIRECTOR_SKIP_KEY or KEY_SPACE ) ) then return end

    marauth.director:RequestSkip()
end

--- Suppress weapon input while a cutscene is active so Space, fire, etc. don't bleed through into the game. The skip key is still observed via PlayerButtonDown.
---@realm client
---@param client Player The local player.
---@param bind string The bind command being pressed.
---@param pressed boolean Whether the bind is being pressed or released.
---@return boolean|nil suppress True to swallow the bind while a cutscene is active.
function ADDON:PlayerBindPress(client, bind, pressed)
    if ( !marauth.director:IsActive() ) then return end

    return true
end
