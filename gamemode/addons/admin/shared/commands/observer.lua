--- Commands for observer mode. Deliberately thin: noclip is the way in and out, so these only cover what a keypress cannot express. `/goto` lives with the other teleports in `teleport.lua`.
---@realm shared

local observer = marauth.admin.observer

marauth.command:Add("spectate", {
    displayName = "@admin.commands.spectate.name",
    description = "@admin.commands.spectate.description",
    aliases     = { "follow" },
    category    = "@admin.shared.category.observer",
    privilege   = MARAUTH_PRIV_OBSERVER,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.spectate.console") end

        if ( !IsValid(target) ) then
            observer:StopSpectating(caller)
            return marauth.language:Pack("admin.commands.spectate.stopped")
        end

        local bSuccess, reason = observer:Spectate(caller, target)
        if ( !bSuccess ) then return isstring(reason) and reason or marauth.language:Pack("admin.commands.spectate.failed") end

        return marauth.language:Pack("admin.commands.spectate.set", target:Nick())
    end,
})
