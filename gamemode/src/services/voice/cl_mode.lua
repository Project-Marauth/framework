--- Client-side voice mode: the rebindable cycle key, the concommand behind it, and the badge under the crosshair naming the mode you're transmitting on. The key only ever asks the server to cycle; the mode itself is server-owned state read back through the `marauth.voicemode` SyncVar.
---@realm client

-- `CurTime()` of the last mode change we saw land, used to fade the badge out after settling back on speak.
marauth.voice.modeLastChange = marauth.voice.modeLastChange or 0

-- Seconds the badge lingers after cycling back to speak. Whisper and yell hold indefinitely, since being stuck on either is worth knowing about mid-scene.
local BADGE_FADE_TIME = 2

-- Distance below the screen centre the badge sits at, in unscaled units.
local BADGE_OFFSET = 8

marauth.option:Add("voice.key", "number", KEY_H, { networked = false, bKeybind = true, category = "@voice.category.keybinds", name = "@voice.option.key" })

--- Asks the server to advance the local player one step through the voice-mode cycle. The badge timer isn't stamped here: it's driven off the SyncVar landing, so `/setvoicemode` and any addon that moves the mode server-side flash the badge too.
---@realm client
function marauth.voice:RequestCycleMode()
    net.Start("marauth.voice.mode.cycle")
    net.SendToServer()
end

concommand.Add("marauth_voicemode_cycle", function()
    marauth.voice:RequestCycleMode()
end)

--- Draws the voice-mode badge under the crosshair. Whisper and yell stay lit for as long as you're on them; speak (the default) fades out over `BADGE_FADE_TIME` after the change so the HUD isn't permanently occupied by the state you're normally in.
---@realm client
function marauth.voice:DrawModeBadge()
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local mode = self:GetMode(client)
    local since = CurTime() - ( self.modeLastChange or 0 )

    local alpha = 255
    if ( mode == MARAUTH_VOICE_MODE_SPEAK ) then
        if ( since > BADGE_FADE_TIME ) then return end

        alpha = math.Clamp(255 * ( 1 - since / BADGE_FADE_TIME ), 0, 255)
    end

    if ( alpha <= 0 ) then return end

    local data = self:GetModeData(mode)

    draw.SimpleTextOutlined(
        "[" .. marauth.language:Translate(data.label) .. "]",
        "marauth.chat.text",
        ScrW() * 0.5,
        ScrH() * 0.5 + ScreenScale(BADGE_OFFSET),
        ColorAlpha(data.color, alpha),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_TOP,
        1,
        ColorAlpha(MARAUTH_COLOR_BLACK, alpha)
    )
end

hook.Add("HUDPaintShaded", "marauth.voice.modeBadge", function()
    marauth.voice:DrawModeBadge()
end)

-- Restart the badge fade whenever our own mode actually lands, whichever path moved it (the cycle key, `/setvoicemode`, or an addon).
hook.Add("EntitySyncVarChanged", "marauth.voice.modeChanged", function(entity, var)
    if ( var != "marauth.voicemode" ) then return end
    if ( !IsValid(marauth.client) or entity != marauth.client ) then return end

    marauth.voice.modeLastChange = CurTime()
end)

-- Cycle on the rebindable voice-mode key (the `voice.key` option, default H). Suppressed while a text entry holds focus so typing an "h" into the chatbox or a Derma field doesn't change how far you're heard.
hook.Add("PlayerPressedButton", "marauth.voice.modeKey", function(client, button)
    local key = tonumber(marauth.option:Get("voice.key", KEY_H)) or KEY_H
    if ( key <= 0 or button != key ) then return end
    if ( IsValid(vgui.GetKeyboardFocus()) ) then return end

    marauth.voice:RequestCycleMode()
end)
