--- Zone effect that periodically damages players standing inside the zone.
marauth.zone.effects:Register("radiation", {
    interval = 1.0,

    --- Deals the configured radiation damage to the player on each interval tick.
    ---@realm server
    ---@param client Player Player standing inside the zone.
    ---@param zone table Zone definition the player is inside.
    ---@param params table Effect parameters; optional `damage` number (defaults to 1).
    ---@param dt number Time in seconds since the previous tick.
    OnStay = function(client, zone, params, dt)
        if ( !SERVER ) then return end
        if ( !client:Alive() ) then return end

        local damage = params.damage or 1
        client:TakeDamage(damage, game.GetWorld(), game.GetWorld())

        hook.Run("OnZoneRadiationTick", client, zone, damage)
    end,
})
