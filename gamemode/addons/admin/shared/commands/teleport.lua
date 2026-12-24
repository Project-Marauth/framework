--- Staff teleport commands: goto, bring, send, tp and return. Registered shared; `OnRun` runs server-side, where `server/teleport.lua` does the moving.
---
--- Every teleport opts out of the immunity gate. Moving somebody, or moving to them, leaves nothing behind that the target cannot undo by walking away, and staff routinely need to reach whoever is standing in an incident whatever rank they hold. Each move remembers where the player stood, so `/return` can take them back.
---@realm shared

local teleport = marauth.admin.teleport

marauth.command:Add("goto", {
    displayName     = "@admin.commands.goto.name",
    description     = "@admin.commands.goto.description",
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bAllowConsole   = false,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.goto.console") end
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( target == caller ) then return marauth.language:Pack("admin.commands.goto.self") end

        local bMoved, reason = teleport:Move(caller, teleport:FindSpotBeside(target, caller), nil, caller, "goto", target)
        if ( !bMoved ) then return reason end

        return marauth.language:Pack("admin.commands.goto.set", target:Nick()), "teleported to " .. target:Nick() .. "."
    end,
})

marauth.command:Add("bring", {
    displayName     = "@admin.commands.bring.name",
    description     = "@admin.commands.bring.description",
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bAllowConsole   = false,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.bring.console") end
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( target == caller ) then return marauth.language:Pack("admin.commands.bring.self") end

        local bMoved, reason = teleport:Move(target, teleport:FindSpotBeside(caller, target), nil, caller, "bring")
        if ( !bMoved ) then return reason end

        target:Notify(marauth.language:Pack("admin.commands.bring.notify", caller:Nick()), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.bring.set", target:Nick()), "brought " .. target:Nick() .. " to themselves."
    end,
})

marauth.command:Add("send", {
    displayName     = "@admin.commands.send.name",
    description     = "@admin.commands.send.description",
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target",      type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.destination", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target, destination)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !IsValid(destination) ) then return marauth.language:Pack("admin.commands.send.destination") end
        if ( target == destination ) then return marauth.language:Pack("admin.commands.send.different") end

        local bMoved, reason = teleport:Move(target, teleport:FindSpotBeside(destination, target), nil, caller, "send", target, destination)
        if ( !bMoved ) then return reason end

        target:Notify(marauth.language:Pack("admin.commands.send.notify", destination:Nick()), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.send.set", target:Nick(), destination:Nick()), "sent " .. target:Nick() .. " to " .. destination:Nick() .. "."
    end,
})

marauth.command:Add("tp", {
    displayName     = "@admin.commands.tp.name",
    description     = "@admin.commands.tp.description",
    aliases         = { "teleport" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bAllowConsole   = false,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(caller) ) then return marauth.language:Pack("admin.commands.tp.console") end

        target = IsValid(target) and target or caller

        local eye = caller:EyePos()
        local trace = util.TraceLine({
            start  = eye,
            endpos = eye + caller:GetAimVector() * MARAUTH_TELEPORT_AIM_RANGE,
            mask   = MASK_PLAYERSOLID,
            filter = { caller, target },
        })

        if ( trace.HitSky or !trace.Hit ) then return marauth.language:Pack("admin.commands.tp.aim") end

        local position = teleport:FindSpotAt(trace.HitPos + trace.HitNormal * 24, target)
        local bMoved, reason = teleport:Move(target, position, nil, caller, "tp")
        if ( !bMoved ) then return reason end

        if ( target == caller ) then
            return marauth.language:Pack("admin.commands.tp.self"), "teleported."
        end

        target:Notify(marauth.language:Pack("admin.commands.tp.notify", caller:Nick()), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.tp.set", target:Nick()), "teleported " .. target:Nick() .. "."
    end,
})

marauth.command:Add("return", {
    displayName     = "@admin.commands.return.name",
    description     = "@admin.commands.return.description",
    aliases         = { "back" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        target = IsValid(target) and target or caller
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.return.console") end

        local bMoved, reason = teleport:Return(target, caller)
        if ( !bMoved ) then return reason end

        if ( target == caller ) then
            return marauth.language:Pack("admin.commands.return.self"), "returned to their previous position."
        end

        target:Notify(marauth.language:Pack("admin.commands.return.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.return.set", target:Nick()), "returned " .. target:Nick() .. " to their previous position."
    end,
})
