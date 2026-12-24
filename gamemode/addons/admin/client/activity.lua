--- Lower-cases the first letter of a line's resolved text, for a finished action that reads after the actor's name.
---@realm client
---@param text string
---@return string lowered
local function lowerFirst(text)
    return string.lower(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

--- Writes one feed line from its phrase key and parts; an action's result is lower-cased once resolved when the server asks for it.
---@realm client
---@param form string Phrase key of the line.
---@return string line
local function composeLine(form, ...)
    if ( form != "admin.server.activity.action" ) then return marauth.language:Get(form, ...) end

    local actor, text, bLower = ...
    if ( bLower == true ) then
        text = lowerFirst(marauth.language:Translate(text))
    end

    return marauth.language:Get(form, actor, text)
end

--- Displays the server's private admin activity feed in the ordinary chat history, escaping user-supplied markup. The server sends the line's phrase key and its parts, so the line is written in each reader's language.
---@realm client
net.Receive("marauth.admin.activity", function()
    local form = net.ReadString()
    local parts = net.ReadTable(true)

    if ( !isstring(form) or form == "" ) then return end
    if ( !IsValid(marauth.ui.chatbox) ) then return end

    local safeMessage = composeLine(form, unpack(parts)):gsub("<", "&lt;"):gsub(">", "&gt;")

    marauth.chatbox:AddText(MARAUTH_COLOR_WARNING, marauth.language:Get("admin.client.activity.prefix"), MARAUTH_COLOR_GRAY_LIGHT, safeMessage)
end)
