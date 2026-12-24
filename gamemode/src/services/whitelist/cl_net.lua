--- Receives the local player's own blacklist entries. Only ever their own, so client code can grey out a barred feature without learning anything about anyone else.
---@realm client

net.Receive("marauth.blacklist.set", function()
    local entries = net.ReadTable(true)
    if ( !istable(entries) ) then return end

    marauth.blacklist.own = entries

    hook.Run("OnBlacklistUpdated", entries)
end)
