--- Zone effect that runs configurable named hooks when a player enters or exits the zone.
marauth.zone.effects:Register("hook", {
    --- Runs the configured `enter` hook with the player and zone on zone entry.
    ---@realm shared
    ---@param client Player Player entering the zone.
    ---@param zone table Zone definition the player entered.
    ---@param params table Effect parameters; expects an `enter` hook name string.
    OnEnter = function(client, zone, params)
        if ( isstring(params.enter) and params.enter != "" ) then
            hook.Run(params.enter, client, zone)
        end
    end,

    --- Runs the configured `exit` hook with the player and zone on zone exit.
    ---@realm shared
    ---@param client Player Player leaving the zone.
    ---@param zone table Zone definition the player left.
    ---@param params table Effect parameters; expects an `exit` hook name string.
    OnExit = function(client, zone, params)
        if ( isstring(params.exit) and params.exit != "" ) then
            hook.Run(params.exit, client, zone)
        end
    end,
})
