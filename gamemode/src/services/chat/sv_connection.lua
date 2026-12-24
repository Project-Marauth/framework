--- Connect / disconnect chat announcements. Joins ride `PlayerInitialSpawn`; leaves ride the engine's `player_disconnect` game event, which still carries the name and reason after the player entity is gone. Both sides are gated by the `MARAUTH_CONFIG_CHAT_*_MESSAGES` config flags.
---@realm server

gameevent.Listen("player_disconnect")

--- Announces a connecting player to everyone already on the server.
---@realm server
---@param client Player The player who just finished connecting.
local function AnnounceConnect(client)
    if ( MARAUTH_CONFIG_CHAT_CONNECT_MESSAGES != true ) then return end
    if ( client:IsBot() and MARAUTH_CONFIG_CHAT_CONNECTION_BOTS != true ) then return end

    local name = client:SteamName()
    if ( hook.Run("ShouldAnnounceConnection", client, name, true) == false ) then return end

    net.Start("marauth.chat.connection")
        net.WriteBool(true)
        net.WriteString(name)
        net.WriteBool(false)
    net.SendOmit(client)
end

--- Announces a disconnecting player to everyone still on the server.
---@realm server
---@param data table The `player_disconnect` game-event payload (`name`, `networkid`, `userid`, `bot`, `reason`).
local function AnnounceDisconnect(data)
    if ( MARAUTH_CONFIG_CHAT_DISCONNECT_MESSAGES != true ) then return end

    local bBot = data.bot == 1 or data.bot == true
    if ( bBot and MARAUTH_CONFIG_CHAT_CONNECTION_BOTS != true ) then return end

    local name = isstring(data.name) and data.name != "" and data.name or ""

    local reason = nil
    if ( MARAUTH_CONFIG_CHAT_DISCONNECT_REASON == true and isstring(data.reason) and data.reason != "" ) then
        reason = data.reason
    end

    if ( hook.Run("ShouldAnnounceConnection", Player(data.userid), name, false) == false ) then return end

    net.Start("marauth.chat.connection")
        net.WriteBool(false)
        net.WriteString(name)
        net.WriteBool(reason != nil)
        if ( reason != nil ) then
            net.WriteString(reason)
        end
    net.Broadcast()
end

hook.Add("PlayerInitialSpawn", "marauth.chat.announceConnect", function(client)
    AnnounceConnect(client)
end)

hook.Add("player_disconnect", "marauth.chat.announceDisconnect", function(data)
    AnnounceDisconnect(data)
end)
