--- Connect hooks for the ban service. Every body here delegates to a named method on `marauth.ban`; the hooks themselves only decide when to ask.
---@realm server

local ban = marauth.ban

--- Answers the connect gate from cache. Runs before any Player entity exists, so it cannot await a query, call `HasPrivilege`, or write anything: `CheckPassword` is not once per connect - a dropped packet, a client retry, the password re-prompt and a `retry` at the console each fire it again, with no paired disconnect to bound them - so anything persistent done here would happen an unknown number of times. For the same reason `OnPlayerConnectRefused(steamID64, name, "ban", reason)` can repeat for one attempt, and a listener has to throttle it.
---@realm server
---@param steamID64 string The joining account.
---@param ipAddress string The address they are connecting from, as `ip:port`.
---@param name string The name they are joining under.
---@return boolean|nil bAllowed False to reject; nil to defer to the stock password check.
---@return string|nil message Disconnect copy, when rejecting.
function ban:HandleCheckPassword(steamID64, ipAddress, name)
    local bBanned, entry = self:Evaluate(MARAUTH_BAN_KIND_STEAMID, steamID64)
    if ( !bBanned ) then
        bBanned, entry = self:Evaluate(MARAUTH_BAN_KIND_IP, ipAddress)
    end

    if ( !bBanned ) then return end

    marauth.util:Print("[ban] rejected " .. tostring(name) .. " (" .. tostring(steamID64) .. "): " .. entry.reason)

    ProtectedCall(hook.Run, "OnPlayerConnectRefused", steamID64, name, "ban", entry.reason)

    return false, self:GetMessage(self:GetKindReason(entry.kind), entry)
end

hook.Add("CheckPassword", "marauth.ban.gate", function(steamID64, ipAddress, svPassword, clPassword, name)
    return ban:HandleCheckPassword(steamID64, ipAddress, name)
end)

-- Backstop for everything the gate could not answer: a device ban has no target until the client reports its cookie, and a cold cache deliberately fails open, so both are caught here instead. Also the first point at which a real Player exists to read a usergroup off.
hook.Add("PlayerAuthed", "marauth.ban.authed", function(client, steamID)
    ban:KickIfBlocked(client)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.ban.usergroup", function(client, current)
    if ( !IsValid(client) ) then return end

    ban:SetCachedGroup(client:SteamID64(), current)
end)

hook.Add("OnDatabaseTablesReady", "marauth.ban.hydrate", function()
    ban:Hydrate()

    timer.Create("marauth.ban.sweep", math.max(5, tonumber(MARAUTH_CONFIG_BAN_SWEEP_INTERVAL) or 60), 0, function()
        ban:Sweep()
    end)
end)
