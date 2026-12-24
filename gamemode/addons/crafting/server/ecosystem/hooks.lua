--- Releases neutral production reservations when disconnected players lose their interaction.
---@param client Player
hook.Add("PlayerDisconnected", "marauth.crafting.ecosystem.PlayerDisconnected", function(client)
    for context in pairs(marauth.production.actions) do
        if ( context.client == client ) then
            marauth.production:Cancel(context)
        end
    end
end)

--- Releases reservations and resource state belonging to a removed station.
---@param entity Entity
hook.Add("EntityRemoved", "marauth.crafting.ecosystem.EntityRemoved", function(entity)
    marauth.gathering.stock[entity] = nil

    for context in pairs(marauth.production.actions) do
        if ( context.station == entity ) then
            marauth.production:Cancel(context)
        end
    end
end)
