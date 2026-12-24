--- The staff entry point into the styling panel.
---@realm shared

marauth.command:Add("stylecharacter", {
    displayName = "@barber.command.stylecharacter.name",
    description = "@barber.command.stylecharacter.description",
    category    = "@barber.category.admin",
    -- Named explicitly rather than letting the service mint a per-command one, because the `barber.style` receiver gates on this same privilege: the command and the write it leads to have to agree on one answer.
    privilege   = MARAUTH_PRIV_BARBER_ADMIN,
    arguments   = {
        { name = "target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(definition, caller, target)
        if ( !marauth.util:IsValidPlayer(target) ) then return "@barber.command.notarget" end
        if ( !istable(target:GetCharacter()) ) then return "@barber.command.nocharacter" end

        net.Start("marauth.barber.open")
            net.WritePlayer(target)
            net.WriteBool(true)
        net.Send(caller)

        marauth.util:PrintDebug("[Barber] " .. caller:SteamName() .. " opened the styling editor on " .. target:SteamName())
    end,
})
