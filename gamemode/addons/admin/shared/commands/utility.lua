--- Miscellaneous admin utility commands (god mode, freezing, ignite, slay, respawn, speed). Teleports live in `teleport.lua`. Registered shared; `OnRun` runs server-side.
---@realm shared

-- ---------------------------------------------------------------------------
-- /god + /ungod
-- ---------------------------------------------------------------------------
marauth.command:Add("god", {
    displayName = "@admin.commands.god.name",
    description = "@admin.commands.god.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:GodEnable()
        target:Notify(marauth.language:Pack("admin.commands.god.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.god.set", target:Nick()), true
    end,
})

marauth.command:Add("ungod", {
    displayName = "@admin.commands.ungod.name",
    description = "@admin.commands.ungod.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:GodDisable()
        target:Notify(marauth.language:Pack("admin.commands.ungod.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.ungod.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /freeze + /unfreeze
-- ---------------------------------------------------------------------------
marauth.command:Add("freeze", {
    displayName = "@admin.commands.freeze.name",
    description = "@admin.commands.freeze.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:Freeze(true)
        target:Notify(marauth.language:Pack("admin.commands.freeze.notify"), MARAUTH_TYPE_WARNING)
        hook.Run("OnPlayerFrozenByStaff", caller, target, true)

        return marauth.language:Pack("admin.commands.freeze.set", target:Nick()), true
    end,
})

marauth.command:Add("unfreeze", {
    displayName = "@admin.commands.unfreeze.name",
    description = "@admin.commands.unfreeze.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:Freeze(false)
        target:Notify(marauth.language:Pack("admin.commands.unfreeze.notify"), MARAUTH_TYPE_NOTICE)
        hook.Run("OnPlayerFrozenByStaff", caller, target, false)

        return marauth.language:Pack("admin.commands.unfreeze.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /ignite + /extinguish
-- ---------------------------------------------------------------------------
marauth.command:Add("ignite", {
    displayName = "@admin.commands.ignite.name",
    description = "@admin.commands.ignite.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.seconds", type = MARAUTH_TYPE.number, min = 1, max = 600, decimals = 0, optional = true, default = 8 },
    },
    OnRun = function(def, caller, target, seconds)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:Ignite(seconds)

        return marauth.language:Pack("admin.commands.ignite.set", target:Nick(), seconds), true
    end,
})

marauth.command:Add("extinguish", {
    displayName = "@admin.commands.extinguish.name",
    description = "@admin.commands.extinguish.description",
    aliases     = { "ext" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:Extinguish()

        return marauth.language:Pack("admin.commands.extinguish.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /resetbones
-- ---------------------------------------------------------------------------
marauth.command:Add("resetbones", {
    displayName = "@admin.commands.resetbones.name",
    description = "@admin.commands.resetbones.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        target = target or caller
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.resetbones.console") end

        for index = 0, ( target:GetBoneCount() or 0 ) - 1 do
            target:ManipulateBoneScale(index, Vector(1, 1, 1))
            target:ManipulateBoneAngles(index, Angle(0, 0, 0))
            target:ManipulateBonePosition(index, Vector(0, 0, 0))
            target:ManipulateBoneJiggle(index, 0)
        end

        return marauth.language:Pack("admin.commands.resetbones.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /slay
-- ---------------------------------------------------------------------------
marauth.command:Add("slay", {
    displayName = "@admin.commands.slay.name",
    description = "@admin.commands.slay.description",
    aliases     = { "kill" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !target:Alive() ) then return marauth.language:Pack("admin.commands.slay.dead", target:Nick()) end

        target:Kill()

        return marauth.language:Pack("admin.commands.slay.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /respawn
-- ---------------------------------------------------------------------------
marauth.command:Add("respawn", {
    displayName = "@admin.commands.respawn.name",
    description = "@admin.commands.respawn.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:Spawn()

        return marauth.language:Pack("admin.commands.respawn.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setspeed - walk and (optional) run speed
-- ---------------------------------------------------------------------------
marauth.command:Add("setspeed", {
    displayName = "@admin.commands.setspeed.name",
    description = "@admin.commands.setspeed.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.walk",   type = MARAUTH_TYPE.number, min = 1, max = 5000, decimals = 0 },
        { name = "@admin.commands.arg.run",    type = MARAUTH_TYPE.number, min = 1, max = 5000, decimals = 0, optional = true },
    },
    OnRun = function(def, caller, target, walk, run)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        run = run or walk
        target:SetWalkSpeed(walk)
        target:SetRunSpeed(run)

        return marauth.language:Pack("admin.commands.setspeed.set", target:Nick(), walk, run), true
    end,
})
