local ADDON = ADDON

-- Delay before the microphone request is applied, mirroring TTT's traitor voice channel. The key event arrives mid-prediction and the request does not reliably take at that point.
local VOICE_APPLY_DELAY = 0.05

-- Latest microphone intent. The deferred apply reads this rather than a captured value, so a rapid tap or an out-of-order timer can never leave the microphone open after the key is back up.
local bVoiceRequested = false

--- Applies the pending microphone request. `permissions.EnableVoiceChat` opens the microphone as if the player had pressed their own speak button, which is the sanctioned route: `+voicerecord` is on the engine's Lua-blocked command list. The first call prompts the player to grant the server microphone permission, and nothing is transmitted until they accept.
---@realm client
local function ApplyVoiceRequest()
    permissions.EnableVoiceChat(bVoiceRequested)
end

--- Queues a microphone request. Both the press and the release go through here so the last intent always wins.
---@realm client
---@param bEnable boolean Whether the microphone should be open.
local function RequestVoice(bEnable)
    bVoiceRequested = bEnable
    timer.Simple(VOICE_APPLY_DELAY, ApplyVoiceRequest)
end

-- Reads a rebindable key option, falling back to its default when it has been cleared.
local function readKey(optionID, fallback)
    local key = tonumber(marauth.option:Get(optionID, fallback)) or fallback
    if ( key <= 0 ) then return nil end

    return key
end

-- Blocks key handling while a text field has focus, so typing a "c" into the chatbox doesn't raise the radio.
local function bTyping()
    return IsValid(vgui.GetKeyboardFocus())
end

--- Enables badge interaction while the menu key is held, and keys the radio up on the transmit key: the microphone is opened and the voice is routed out over the frequency rather than into the room. Holding the key mid-sentence switches an in-progress transmission over to the radio, and releasing switches it back.
---@realm client
---@param client Player The local player.
---@param button number Key code pressed.
function ADDON:PlayerButtonDown(client, button)
    if ( client != marauth.client ) then return end
    if ( bTyping() or hook.Run("ShouldBlockKeybinds", client) == true ) then return end

    if ( button == readKey("radio.key", KEY_C) ) then
        marauth.radio:ShowBadge()
        return
    end

    if ( button != readKey("radio.talk", KEY_B) ) then return end
    if ( !marauth.radio:IsLive(client) ) then return end

    net.Start("marauth.radio.transmit")
        net.WriteBool(true)
    net.SendToServer()

    RequestVoice(true)
end

--- Releases badge interaction on menu-key release without hiding the badge or closing the menu; releasing the transmit key closes the microphone, including any recording started with the normal voice bind.
---@realm client
---@param client Player The local player.
---@param button number Key code released.
function ADDON:PlayerButtonUp(client, button)
    if ( client != marauth.client ) then return end

    if ( button == readKey("radio.key", KEY_C) ) then
        marauth.radio:HideBadge()
        return
    end

    if ( button != readKey("radio.talk", KEY_B) ) then return end

    net.Start("marauth.radio.transmit")
        net.WriteBool(false)
    net.SendToServer()

    RequestVoice(false)
end

--- Swaps a keyed-up player's speaker indicator to the radio icon set, so a voice arriving over the net reads differently from one arriving through the air.
---@realm client
---@param client Player The talking player.
---@return string|nil id `"radio"` while they are transmitting, otherwise nil to leave the icon alone.
function ADDON:GetPlayerVoiceIcon(client)
    if ( !marauth.radio:IsTransmitting(client) ) then return end

    return "radio"
end

--- Moves the badge above the context menu as it opens, so it stays clickable on the shared key.
---@realm client
function ADDON:ContextMenuOpened()
    marauth.radio:ParentBadge()
end

--- Returns the badge to the screen once the context menu closes.
---@realm client
function ADDON:ContextMenuClosed()
    marauth.radio:ParentBadge()
end
