--- Opens supported targets on the initial use press.
hook.Add("KeyPress", "marauth.entityMenu.KeyPress", function(client, key)
    if ( key == IN_USE ) then marauth.entityMenu:BeginHold(client) end
end)

--- Rearms opening after the use key is released.
hook.Add("KeyRelease", "marauth.entityMenu.KeyRelease", function(client, key)
    if ( key == IN_USE ) then
        client:RemoveTimer("entityMenu.open")
        marauth.entityMenu.held[client] = nil
    end
end)

--- Reserves supported targets for the action menu.
hook.Add("PlayerUse", "marauth.entityMenu.PlayerUse", function(client, target)
    if ( marauth.entityMenu:Supports(client, target) ) then return false end
end)

--- Invalidates open sessions when their physical or character context changes.
hook.Add("Think", "marauth.entityMenu.Think", function()
    for client, context in pairs(marauth.entityMenu.sessions) do
        if ( IsValid(client) and context.expires >= CurTime() and marauth.entityMenu:IsCurrent(client, context) ) then continue end

        marauth.entityMenu.sessions[client] = nil
        if ( IsValid(client) ) then
            net.Start("marauth.entityMenu.close")
            net.Send(client)
        end
    end
end)

--- Removes disconnected players from transient menu state.
hook.Add("PlayerDisconnected", "marauth.entityMenu.PlayerDisconnected", function(client)
    marauth.entityMenu.sessions[client] = nil
    marauth.entityMenu.held[client] = nil
end)

--- Discards stale sessions during hot reload while requiring held use to be released.
hook.Add("OnReloaded", "marauth.entityMenu.OnReloaded", function()
    for client in pairs(marauth.entityMenu.sessions) do
        if ( IsValid(client) ) then
            net.Start("marauth.entityMenu.close")
            net.Send(client)
        end
    end

    marauth.entityMenu.sessions = {}

    for _, client in player.Iterator() do
        client:RemoveTimer("entityMenu.open")
        marauth.entityMenu.held[client] = client:KeyDown(IN_USE) or nil
        local active = marauth.interaction.active[client:SteamID64()]
        if ( active and active.ctx.bEntityMenu ) then marauth.interaction:Cancel(client) end
    end
end)
