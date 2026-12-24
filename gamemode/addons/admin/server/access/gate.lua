--- The gate itself: the connect-time rejection, the post-auth backstop, the expiry sweep, and the usergroup cache refresh. Everything here delegates to a named method on `marauth.admin.access` so the hooks stay one line each.
---@realm server

local access = marauth.admin.access

--- Rejects a connection attempt. Runs before the client downloads the map or any workshop content, which is the whole point of gating here instead of at spawn: an unlisted player is turned away in the connect dialog rather than after a several-minute download. A refusal fires `OnPlayerConnectRefused(steamID64, name, "access", reason)`, which can repeat for one attempt because the engine re-asks.
---@realm server
---@param steamID64 string The joining account.
---@param name string The joining player's Steam name, used only for the log line.
---@return boolean|nil bAllowed `false` to reject; nil to let the stock password check decide.
---@return string|nil message Disconnect reason shown to the rejected client.
function access:HandleCheckPassword(steamID64, name)
    local bAllowed, reason, entry = self:Evaluate(steamID64)
    if ( bAllowed ) then return end

    local message = self:GetMessage(reason, entry)
    marauth.util:Print("[access] rejected " .. tostring(name) .. " (" .. tostring(steamID64) .. "): " .. tostring(reason) .. "\n" .. message)

    ProtectedCall(hook.Run, "OnPlayerConnectRefused", steamID64, name, "access", reason)

    return false, message
end

--- Re-runs the gate against a player who is already on the server, kicking them when they no longer pass. Used as the post-auth backstop, by the expiry sweep, and after any mutation that could have locked someone out mid-session.
---
--- The cached group is refreshed from the live player first. `Evaluate` has to read a cache because `CheckPassword` has no player to ask, but here there is one, and a group set by something that never fired `OnPlayerUsergroupChanged` - a third-party admin mod, a console `setgroup` on a foreign system - would otherwise leave the cache lying about who may bypass.
---@realm server
---@param client Player
---@return boolean bKicked
function access:KickIfBlocked(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end
    if ( client:IsBot() or client:IsListenServerHost() ) then return false end

    local steamID64 = client:SteamID64()
    if ( !self:IsSteamID64(steamID64) ) then return false end

    self:SetCachedGroup(steamID64, client:GetUserGroup())

    local bAllowed, reason, entry = self:Evaluate(steamID64)
    if ( bAllowed ) then return false end

    local message = self:GetMessage(reason, entry)
    marauth.util:Print("[access] kicked " .. client:Nick() .. " (" .. steamID64 .. "): " .. tostring(reason))

    marauth.player:ReportSanction(steamID64, "kick", message, istable(entry) and entry.addedBy or "CONSOLE", 0)

    client:Kick(message, "access")

    return true
end

--- Re-runs the gate against everyone currently connected. Called when enforcement is switched on, so closing the server actually closes it rather than only affecting the next join.
---@realm server
---@return number kicked
function access:EnforceOnline()
    local kicked = 0

    for _, target in player.Iterator() do
        if ( self:KickIfBlocked(target) ) then
            kicked = kicked + 1
        end
    end

    return kicked
end

--- Prunes lapsed entries and removes anyone whose timed pass just ran out.
---@realm server
function access:Sweep()
    if ( !self.bReady ) then return end

    local expired = self:PruneExpired()
    if ( #expired == 0 ) then return end

    marauth.util:PrintDebug("[access] pruned " .. #expired .. " expired entries.")

    for i = 1, #expired do
        local target = player.GetBySteamID64(expired[i].steamID64)
        if ( IsValid(target) ) then
            self:KickIfBlocked(target)
        end
    end
end

hook.Add("CheckPassword", "marauth.admin.access.gate", function(steamID64, ipAddress, svPassword, clPassword, name)
    return access:HandleCheckPassword(steamID64, name)
end)

-- Backstop for anything that reaches the server without passing through `CheckPassword` - a listen server promoted to a dedicated one, a reconnect during hydration, or a future admin mod that answers the password check itself.
hook.Add("PlayerAuthed", "marauth.admin.access.authed", function(client, steamID)
    access:KickIfBlocked(client)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.admin.access.usergroup", function(client, current)
    if ( !IsValid(client) ) then return end

    access:SetCachedGroup(client:SteamID64(), current)
end)

hook.Add("OnDatabaseTablesReady", "marauth.admin.access.hydrate", function()
    access:Hydrate()

    timer.Create("marauth.admin.access.sweep", math.max(5, tonumber(MARAUTH_CONFIG_ACCESS_SWEEP_INTERVAL) or 60), 0, function()
        access:Sweep()
    end)
end)
