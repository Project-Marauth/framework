--- Stand-up command. Each pose category registers its own command from `marauth.posing:RegisterCategory`. It also ends an action wheel emote, so one command always gets a player out of whatever animation they started.
---@realm shared

marauth.command:Add("animstop", {
    displayName = "@posing.command.stand",
    description = "@posing.command.stand.description",
    category = "@actionwheel.category.animations",
    bAllowConsole = false,
    OnRun = function(def, caller)
        marauth.posing:Stand(caller)

        if ( marauth.actionwheel ) then
            marauth.actionwheel:StopEmote(caller)
        end
    end,
})
