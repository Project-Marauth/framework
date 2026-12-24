--[[
    marauth.voice (client)
    3D2D speaker indicator. Tracks every audible talker in a per-player state
    table, eases an alpha toward speaking/silent so the icon fades in and out,
    smooths the live `Player:VoiceVolume()` reading, and draws the icon set's
    mover texture scaled by that volume above the talker's head.
]]

marauth.voice.speakers = marauth.voice.speakers or {}
marauth.voice.materials = marauth.voice.materials or {}

local DISTANCE_FADE_START = 0.75
local ICON_3D2D_SCALE = 0.0625

--- Returns a cached `IMaterial` for a texture path, creating it on first use.
---@realm client
---@param path string
---@return IMaterial
function marauth.voice:GetMaterial(path)
    local cached = self.materials[path]
    if ( cached ) then return cached end

    cached = Material(path, "smooth mips")
    self.materials[path] = cached

    return cached
end

--- Resolves the icon set to draw for a talker. Addons can return a registered icon id from the `GetPlayerVoiceIcon` hook (e.g. `"radio"` while the talker transmits over a radio); anything unregistered falls back to `"mic"`.
---@realm client
---@param client Player The talking player.
---@return table # `{ base = string, mover = string }`.
function marauth.voice:ResolveIcon(client)
    return self:GetIcon(self:ResolveIconID(client)) or self:GetIcon("mic")
end

--- Holds a talker's indicator open regardless of whether they are transmitting audio, and releases it again. Used by systems that key a player up, where the microphone opens a moment after the key does, so the indicator shows the instant they key up rather than whenever audio starts flowing.
---@realm client
---@param client Player The player whose indicator to hold.
---@param bHold boolean Whether to keep the indicator open.
function marauth.voice:HoldSpeaker(client, bHold)
    if ( !IsValid(client) ) then return end

    local state = self.speakers[client]

    if ( !bHold ) then
        if ( state ) then state.bHeld = false end
        return
    end

    if ( !state ) then
        state = { alpha = 0, volume = 0 }
        self.speakers[client] = state
    end

    state.bHeld = true
end

--- Returns how far a talker's overhead indicator stays visible, in units. Defaults to their voice range, including the selected voice mode and any range overrides; addons can override visibility through `GetPlayerVoiceIconRange`.
---@realm client
---@param client Player The talking player.
---@return number range Visible radius in units.
function marauth.voice:GetIconRange(client)
    local override = hook.Run("GetPlayerVoiceIconRange", client)
    if ( isnumber(override) ) then return math.max(override, 0) end

    return self:GetRange(client)
end

--- Eases per-speaker fade and volume state. Called every Think tick.
---@realm client
function marauth.voice:Update()
    local frameTime = FrameTime()
    local fadeSpeed = frameTime * MARAUTH_VOICE_FADE_SPEED
    local volumeBlend = math.min(frameTime * MARAUTH_VOICE_VOLUME_SMOOTHING, 1)

    for _, client in player.Iterator() do
        local bSpeaking = client:IsSpeaking()
        local state = self.speakers[client]

        if ( !state ) then
            if ( !bSpeaking ) then continue end

            state = { alpha = 0, volume = 0 }
            self.speakers[client] = state
        end

        local bOpen = bSpeaking or state.bHeld

        state.alpha = math.Approach(state.alpha, bOpen and 1 or 0, fadeSpeed)
        state.volume = Lerp(volumeBlend, state.volume, bSpeaking and math.Clamp(client:VoiceVolume() * 2, 0, 1) or 0)

        if ( !bOpen and state.alpha <= 0 ) then
            self.speakers[client] = nil
        end
    end

    for client in pairs(self.speakers) do
        if ( !IsValid(client) ) then
            self.speakers[client] = nil
        end
    end
end

--- Resolves the world-space anchor for a talker's indicator: the head bone when available, otherwise the top of the collision bounds, both raised by the configured offset.
---@realm client
---@param client Player The talking player (assumed valid).
---@return Vector # World-space draw position.
function marauth.voice:GetDrawPosition(client)
    local head = client:LookupBone("ValveBiped.Bip01_Head1")
    if ( head ) then
        local matrix = client:GetBoneMatrix(head)
        if ( matrix ) then
            return matrix:GetTranslation() + Vector(0, 0, MARAUTH_VOICE_ICON_OFFSET)
        end
    end

    local maxs = client:OBBMaxs()

    return client:GetPos() + Vector(0, 0, maxs.z + MARAUTH_VOICE_ICON_OFFSET)
end

--- Draws one talker's indicator in 3D2D: the static base texture at the configured size and the mover texture over it, cropped so only the bottom of its fill band shows. The smoothed voice volume sets how much of the band is revealed, from `MARAUTH_VOICE_MOVER_REVEAL_MIN` when quiet to all of it when loud, so the fill climbs the whole shape rather than a fixed strip of the icon.
---@realm client
---@param client Player The talking player (assumed valid).
---@param state table Per-speaker state (`alpha`, `volume`).
---@param fade number Final fade in [0, 1] (speaking fade combined with distance fade).
function marauth.voice:DrawSpeaker(client, state, fade)
    local id = self:ResolveIconID(client)
    local icon = self:GetIcon(id)
    if ( !istable(icon) ) then return end

    local position = self:GetDrawPosition(client)
    local angle = Angle(0, EyeAngles().y, 0)

    angle:RotateAroundAxis(angle:Forward(), 90)
    angle:RotateAroundAxis(angle:Right(), 90)

    local color = ColorAlpha(MARAUTH_COLOR_WHITE, 255 * fade)
    local size = ScreenScale(MARAUTH_VOICE_ICON_SIZE)
    local reveal = Lerp(state.volume, MARAUTH_VOICE_MOVER_REVEAL_MIN, 1)

    local base = self:GetMaterial(icon.base)
    local drawGlyph = base:IsError() and self:GetGlyph(id) or nil

    cam.IgnoreZ(true)
    cam.Start3D2D(position, angle, ICON_3D2D_SCALE)

        if ( drawGlyph ) then
            drawGlyph(-size / 2, -size, size, color, reveal)
        else
            marauth.render.DrawMaterial(0, -size / 2, -size, size, size, color, base)

            local fillTop = icon.fillTop or 0
            local fillBottom = icon.fillBottom or 1
            local cut = fillBottom - ( fillBottom - fillTop ) * reveal

            surface.SetDrawColor(color)
            surface.SetMaterial(self:GetMaterial(icon.mover))
            surface.DrawTexturedRectUV(-size / 2, -size + size * cut, size, size * ( fillBottom - cut ), 0, cut, 1, fillBottom)
        end

    cam.End3D2D()
    cam.IgnoreZ(false)
end

--- Renders every tracked speaker. Skips the local player in first person, invisible fades, and talkers past the audible range; talkers approaching the range limit fade out with distance.
---@realm client
function marauth.voice:Draw()
    local localPlayer = marauth.client
    local eyePos = EyePos()

    for client, state in pairs(self.speakers) do
        if ( !IsValid(client) or state.alpha <= 0.01 ) then continue end
        if ( client == localPlayer and !localPlayer:ShouldDrawLocalPlayer() ) then continue end

        local range = self:GetIconRange(client)
        if ( range <= 0 ) then continue end

        local distance = eyePos:Distance(client:GetPos())
        if ( distance > range ) then continue end

        local distanceFade = 1 - math.Clamp(( distance - range * DISTANCE_FADE_START ) / ( range * ( 1 - DISTANCE_FADE_START ) ), 0, 1)
        local fade = state.alpha * distanceFade
        if ( fade <= 0.01 ) then continue end

        self:DrawSpeaker(client, state, fade)
    end
end

hook.Add("Think", "marauth.voice.Update", function()
    if ( !IsValid(marauth.client) ) then return end

    marauth.voice:Update()
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.voice.Draw", function(bDepth, bSky, bSky3D)
    if ( bSky or bSky3D ) then return end
    if ( !IsValid(marauth.client) ) then return end

    marauth.voice:Draw()
end)
