--- Server-side hook wiring for the storage subsystem: DB hydration, map binding, PlayerUse → F1 open, session cleanup on disconnect.
---@realm server

-- Pull every persisted record once the storage table is up.
hook.Add("OnDatabaseTablesReady", "marauth.storage.loadAll", function()
    marauth.storage:LoadAll()
end)

-- Stamp every bound entity on map start. `OnStorageRecordsLoaded` runs after LoadAll so attached records are restored before bindings are matched.
hook.Add("InitPostEntity", "marauth.storage.bindMap", function()
    marauth.storage:BindEntitiesForMap(game.GetMap())
end)

hook.Add("PostCleanupMap", "marauth.storage.bindMap", function()
    marauth.storage:BindEntitiesForMap(game.GetMap())
end)

hook.Add("OnStorageRecordsLoaded", "marauth.storage.rebindOnReload", function()
    marauth.storage:BindEntitiesForMap(game.GetMap())
end)

-- USE on a bound entity opens the F1 menu only when the resolve + access check actually succeed. Refused opens (someone else's locker, no free slot, etc.) fire a notification instead of popping the tab just to immediately deny: keeps the UX honest about whether the player can interact.
hook.Add("PlayerUse", "marauth.storage.openMenu", function(client, entity)
    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !IsValid(entity) ) then return end

    local bindingKey = marauth.storage:GetEntityBindingKey(entity)
    if ( !bindingKey ) then return end

    local key = client:SteamID64()
    marauth.storage.useThrottle = marauth.storage.useThrottle or {}
    local last = marauth.storage.useThrottle[key] or 0
    if ( CurTime() - last < 0.5 ) then return end

    marauth.storage.useThrottle[key] = CurTime()

    marauth.storage:ResolveRecordForBinding(bindingKey, client, function(record, refusal)
        if ( !istable(record) ) then
            local payload = {
                ok     = false,
                code   = "UNAVAILABLE",
                reason = isstring(refusal) and refusal or "@storage.unavailable",
            }

            net.Start("marauth.storage.actionResult")
                net.WriteTable(payload)
            net.Send(client)

            return
        end

        if ( !marauth.storage:CanAccess(client, record) ) then
            local payload = {
                ok     = false,
                code   = "ACCESS",
                reason = "@storage.access",
            }

            net.Start("marauth.storage.actionResult")
                net.WriteTable(payload)
            net.Send(client)

            return
        end

        net.Start("marauth.storage.requestMenu")
        net.Send(client)
    end)
end)

-- Drop sessions when the player disconnects so the table doesn't grow unbounded.
hook.Add("PlayerDisconnected", "marauth.storage.cleanupSessions", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local key = client:SteamID64()
    marauth.storage.sessions[key] = nil

    if ( istable(marauth.storage.useThrottle) ) then
        marauth.storage.useThrottle[key] = nil
    end
end)

-- Character coming online: refresh ownership stamps for any of their records so other players' nameplates start showing the real name instead of "Claimed".
hook.Add("OnCharacterLoaded", "marauth.storage.refreshStampsForOwner", function(_, character)
    if ( !istable(character) ) then return end

    local charID = tonumber(character.id) or 0
    if ( charID == 0 ) then return end

    for _, record in pairs(marauth.storage.records) do
        if ( record:GetCharID() == charID ) then
            marauth.storage:UpdateStampsForRecord(record:GetID())
        end
    end
end)
