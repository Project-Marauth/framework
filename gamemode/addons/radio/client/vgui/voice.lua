--- Radio presence in the HUD voice panel. A keyed-up player's row carries the walkie-talkie glyph instead of the microphone, and the local player's row reads "Radioing" rather than naming their voice mode. The row is also held open for as long as the player is keyed up, so it appears the instant they press the transmit key rather than trailing the microphone actually opening.
---@realm client

-- The label a keyed-up local player's row carries, in place of their voice mode's verb.
local TRANSMIT_LABEL = "radio.voice.transmitting"

-- The voice panel draws its badge contents from primitives, so the radio icon set registers the same walkie-talkie the HUD badge uses. Wrapped rather than passed straight through because the drawer is a method and the panel calls it as a plain function.
marauth.voice:RegisterGlyph("radio", function(x, y, size, color, fill)
    marauth.radio:DrawGlyph(x, y, size, color, fill)
end)

hook.Add("GetPlayerVoiceLabel", "marauth.radio.voiceLabel", function(client)
    if ( client != marauth.client ) then return end
    if ( !marauth.radio:IsTransmitting(client) ) then return end

    return marauth.language:Get(TRANSMIT_LABEL)
end)

--- Releases the former fixed radio indicator range on reload so visibility follows the talker's voice range.
hook.Remove("GetPlayerVoiceIconRange", "marauth.radio.iconRange")

-- Raise the walkie-talkie above a player's head, and the local player's voice-panel row, the moment they key up. Both are held rather than driven by audio, so neither waits on the microphone opening (or on the player granting microphone permission the first time they transmit).
hook.Add("EntitySyncVarChanged", "marauth.radio.transmitIndicators", function(entity, var, value)
    if ( var != MARAUTH_RADIO_KEY_TRANSMITTING ) then return end
    if ( !IsValid(entity) or !entity:IsPlayer() ) then return end

    local bTransmitting = value == true

    marauth.voice:HoldSpeaker(entity, bTransmitting)

    if ( entity != marauth.client ) then return end

    marauth.voicePanel:Hold(entity, bTransmitting)
end)
