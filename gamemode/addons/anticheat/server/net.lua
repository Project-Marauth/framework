--- Inbound traffic for the anti-cheat: the identity reply every client sends, and the panel's controls.
---
--- Every handler re-derives authority server-side, and every one of them opens by checking the player is still there - a reply can arrive after its sender has gone, and a database callback fired from in here will outlive them far more often than not.
---@realm server

local anticheat = marauth.anticheat

--- Answers one panel request with a line for the notification feed.
---@realm server
---@param client Player
---@param bSuccess boolean
---@param message string
local function respond(client, bSuccess, message)
    net.Start("marauth.anticheat.result")
        net.WriteBool(bSuccess == true)
        net.WriteString(message)
    net.Send(client)
end

--- Whether a player may look at the anti-cheat panel.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canView(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !istable(marauth.admin) ) then return client:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_VIEW) end

    return marauth.admin:CanAccessSection(client, "anticheat")
end

--- Whether a player may change anything, answering them when they may not.
---@realm server
---@param client Player
---@return boolean bAllowed
local function canManage(client)
    if ( !canView(client) ) then return false end

    if ( !client:HasPrivilege(MARAUTH_PRIV_ANTICHEAT_MANAGE) ) then
        respond(client, false, "@anticheat.result.denied")
        return false
    end

    return true
end

-- Registered with `bNoDelay` because this is the second half of an exchange the server started, and the dispatcher's per-player cooldown would drop it as a duplicate whenever a client answered promptly - which is exactly the clients that are behaving.
net.Receive("marauth.anticheat.identity", function(len, client)
    local cookie = net.ReadString()
    local params = net.ReadTable()

    if ( !marauth.util:IsValidPlayer(client) ) then return end

    anticheat:HandleIdentity(client, cookie, params)
end)

net.Receive("marauth.anticheat.request", function(len, client)
    if ( !canView(client) ) then return end

    anticheat:SendTo(client)
end)

net.Receive("marauth.anticheat.toggle", function(len, client)
    local bEnforce = net.ReadBool()
    if ( !canManage(client) ) then return end

    local bEnforcing = anticheat:SetEnforcing(bEnforce == true, client)

    respond(client, true, bEnforcing and "@anticheat.enforce.on" or "@anticheat.enforce.off")
end)

net.Receive("marauth.anticheat.exempt", function(len, client)
    local steamID64 = net.ReadString()
    local bExempt = net.ReadBool()

    if ( !canManage(client) ) then return end
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    if ( !anticheat:SetExempt(steamID64, bExempt == true, client) ) then
        return respond(client, false, "@anticheat.result.exempt.failed")
    end

    respond(client, true, marauth.language:Pack(bExempt and "anticheat.exempt.on" or "anticheat.exempt.off", steamID64))
end)

net.Receive("marauth.anticheat.link", function(len, client)
    local idA = net.ReadString()
    local idB = net.ReadString()
    local reason = net.ReadString()

    if ( !canManage(client) ) then return end

    idA = marauth.util:ResolveSteamID64(idA)
    idB = marauth.util:ResolveSteamID64(idB)

    if ( !idA or !idB ) then
        return respond(client, false, "@anticheat.accounts.unreadable")
    end

    if ( !anticheat:Link(idA, idB, client, reason) ) then
        return respond(client, false, "@anticheat.link.failed")
    end

    respond(client, true, marauth.language:Pack("anticheat.link.done", idA, idB))
end)

net.Receive("marauth.anticheat.dismiss", function(len, client)
    local steamID64 = net.ReadString()
    local kind = net.ReadString()

    if ( !canManage(client) ) then return end
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    anticheat:ClearFlag(steamID64, isstring(kind) and kind or nil)

    hook.Run("OnAnticheatFlagDismissed", steamID64, isstring(kind) and kind or nil, client)

    respond(client, true, "@anticheat.result.dismissed")
end)
