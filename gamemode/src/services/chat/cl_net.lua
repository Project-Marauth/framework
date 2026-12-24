--- Client-side chat + command networking. Renders incoming `chat.message` payloads through the existing `marauth.chatbox` panel, falling back to the chat class's per-listener formatter when defined.
---@realm client

-- Colour of the tag that names where a line was overheard from. A literal, because chat loads before the shared colour constants exist.
local SOURCE_COLOR = Color(110, 180, 200)

--- Escapes markup brackets in player-typed text so it renders literally instead of being parsed as `<color>`, `<font>` or `<img>` tags.
---@param text string
---@return string
local function EscapeMarkup(text)
    return ( string.gsub(string.gsub(text, "<", "&lt;"), ">", "&gt;") )
end

--- Renders an incoming chat message through its registered chat class, honouring `ShouldFormatMessage` and per-listener formatters. A `GetChatMessageSource(speaker, uniqueID, text, data)` listener can name what the local player heard the line through, such as a device they are listening from elsewhere on the map, and that name is set in front of the line in brackets. Every line formatted this way is announced through `OnChatMessageAdded(speaker, uniqueID, text, data, args)` just before it reaches the chatbox, where `args` are the colours and markup strings the chatbox is about to show.
---@realm client
---@param speaker Player The player who sent the message.
---@param uniqueID string The registered chat class identifier.
---@param text string The message text.
---@param data table Extra per-message data passed to the chat class.
net.Receive("marauth.chat.message", function()
    local speaker
    if ( net.ReadBool() ) then
        speaker = net.ReadPlayer()
    end

    local uniqueID = net.ReadString()
    local text = net.ReadString()
    local data = net.ReadTable()

    if ( !isstring(uniqueID) ) then return end

    local class = marauth.chat.classes[uniqueID]
    if ( !istable(class) ) then
        marauth.util:PrintWarning("[CHAT] Received unknown class \"" .. tostring(uniqueID) .. "\"")
        return
    end

    local safeText = isstring(text) and EscapeMarkup(text) or ""

    if ( hook.Run("ShouldFormatMessage", speaker, uniqueID, text, data) == false ) then
        if ( IsValid(marauth.ui.chatbox) ) then
            marauth.chatbox:AddText(class.color or MARAUTH_COLOR_WHITE, safeText)
        end

        return
    end

    if ( isfunction(class.OnChatAdd) ) then
        class:OnChatAdd(speaker, text, data)
        return
    end

    local renderer = class.OnRun
    if ( IsValid(speaker) and speaker != marauth.client and isfunction(class.OnFormatForListener) ) then
        renderer = class.OnFormatForListener
    end

    if ( !isfunction(renderer) ) then return end

    local args = nil
    if ( renderer == class.OnFormatForListener ) then
        args = { class:OnFormatForListener(speaker, marauth.client, safeText, data) }
    else
        args = { class:OnRun(speaker, safeText, data) }
    end

    local source = hook.Run("GetChatMessageSource", speaker, uniqueID, text, data)
    if ( isstring(source) and source != "" ) then
        table.insert(args, 1, SOURCE_COLOR)
        table.insert(args, 2, "[" .. source .. "] ")
    end

    hook.Run("OnChatMessageAdded", speaker, uniqueID, text, data, args)

    if ( IsValid(marauth.ui.chatbox) ) then
        marauth.chatbox:AddText(unpack(args))
    end
end)

--- Displays a server-sent command error in the chatbox using the error colour.
---@realm client
---@param message string The error message to display.
net.Receive("marauth.command.error", function()
    local message = net.ReadString()
    if ( !isstring(message) or message == "" ) then return end
    if ( !IsValid(marauth.ui.chatbox) ) then return end

    marauth.chatbox:AddText(MARAUTH_COLOR_ERROR, marauth.language:Translate(message))
end)
