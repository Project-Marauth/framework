--- Records people arriving and leaving, and everything said in chat.
---@realm server

local logs = marauth.admin.logs

--- Records a player connecting, once their account has loaded.
---@realm server
---@param client Player
function logs:OnPlayerReady(client)
    if ( !self:IsHuman(client) ) then return end

    self:Add("player_connect", { name = client:SteamName(), steamId = client:SteamID64() })
end

--- Records a player leaving and how long they were on.
---@realm server
---@param client Player
function logs:OnPlayerLeft(client)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.seconds = math.floor(client:TimeConnected())
    self:Add("player_disconnect", payload)
end

--- Records a chat line once it has been sent, in whichever channel it went out on.
---@realm server
---@param speaker Player
---@param channel string Chat class id.
---@param text string
function logs:OnChatSent(speaker, channel, text)
    if ( !self:IsHuman(speaker) or !isstring(text) or text == "" ) then return end

    local payload = self:Snapshot(speaker)
    payload.channel = tostring(channel or "")
    payload.text = text
    self:Add("chat", payload)
end

logs:Listen("PlayerReady", "members.connect", function(client)
    logs:OnPlayerReady(client)
end)

logs:Listen("PlayerDisconnected", "members.disconnect", function(client)
    logs:OnPlayerLeft(client)
end)

logs:Listen("PostPlayerSay", "members.chat", function(speaker, channel, text)
    logs:OnChatSent(speaker, channel, text)
end)
