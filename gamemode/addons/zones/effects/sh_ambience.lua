--- Zone effect that overrides a player's ambience while inside the zone and clears it on exit.
marauth.zone.effects:Register("ambience", {
    --- Applies the configured ambience override to the player on zone entry.
    ---@realm server
    ---@param client Player Player entering the zone.
    ---@param zone table Zone definition the player entered.
    ---@param params table Effect parameters; expects a `style` string and optional `stage`.
    OnEnter = function(client, zone, params)
        if ( !SERVER ) then return end
        if ( !isstring(params.style) ) then return end
        if ( !client.SetAmbienceOverride ) then return end

        client:SetAmbienceOverride(params.style, params.stage, nil)
    end,

    --- Clears the player's ambience override on zone exit.
    ---@realm server
    ---@param client Player Player leaving the zone.
    ---@param zone table Zone definition the player left.
    ---@param params table Effect parameters.
    OnExit = function(client, zone, params)
        if ( !SERVER ) then return end
        if ( !client.ClearAmbienceOverride ) then return end

        client:ClearAmbienceOverride()
    end,
})
