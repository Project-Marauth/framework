--- Renders the connect / disconnect announcements sent by `sv_connection.lua` into the chatbox.
---@realm client

-- Muted, desaturated takes on the success/error palette entries: a connection notice is background chatter and shouldn't read louder than what players actually say.
local CONNECT_COLOR    = Color(130, 155, 130)
local DISCONNECT_COLOR = Color(160, 125, 125)
local BODY_COLOR       = Color(140, 140, 140)

--- Prints a connection line. Names and reasons arrive as plain strings, so `AddText` escapes any markup they contain.
---@realm client
---@param bConnected boolean True for a join, false for a leave.
---@param name string Steam name of the player who joined or left.
---@param reason string|nil Engine-supplied disconnect reason, when the server is configured to include it.
net.Receive("marauth.chat.connection", function()
    local bConnected = net.ReadBool()
    local name = net.ReadString()

    local reason
    if ( net.ReadBool() ) then
        reason = net.ReadString()
    end

    if ( !isstring(name) ) then return end
    if ( !IsValid(marauth.ui.chatbox) ) then return end

    if ( name == "" ) then
        name = marauth.language:Get("chat.connection.unknown")
    end

    local color = bConnected and CONNECT_COLOR or DISCONNECT_COLOR
    local suffix = bConnected and marauth.language:Get("chat.connection.joined") or marauth.language:Get("chat.connection.left")

    if ( !bConnected and isstring(reason) and reason != "" ) then
        suffix = marauth.language:Get("chat.connection.left.reason", reason)
    end

    marauth.chatbox:AddText(color, name, BODY_COLOR, suffix)
end)

-- Swallows the engine's own "has joined the game" / "has left the game" lines so they can't double up with ours. The default chat HUD is hidden by `hooks/cl_hooks.lua`, so this is belt-and-braces rather than the only gate.
hook.Add("ChatText", "marauth.chat.suppressJoinLeave", function(index, name, text, kind)
    if ( kind != "joinleave" ) then return end
    if ( MARAUTH_CONFIG_CHAT_CONNECT_MESSAGES != true and MARAUTH_CONFIG_CHAT_DISCONNECT_MESSAGES != true ) then return end

    return true
end)
