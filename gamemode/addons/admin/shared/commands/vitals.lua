--- Admin commands that manipulate player vitals (health and armor). Registered shared so the client knows them for autocomplete; the `OnRun` bodies execute server-side via `marauth.command:Run`.
---@realm shared

-- ---------------------------------------------------------------------------
-- /sethealth
-- ---------------------------------------------------------------------------
marauth.command:Add("sethealth", {
    displayName = "@admin.commands.sethealth.name",
    description = "@admin.commands.sethealth.description",
    aliases     = { "hp" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !target:Alive() ) then return marauth.language:Pack("admin.commands.sethealth.dead") end

        if ( amount > target:GetMaxHealth() ) then
            target:SetMaxHealth(amount)
        end

        target:SetHealth(amount)
        target:Notify(marauth.language:Pack("admin.commands.sethealth.notify", amount), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.sethealth.set", target:Nick(), amount), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setmaxhealth
-- ---------------------------------------------------------------------------
marauth.command:Add("setmaxhealth", {
    displayName = "@admin.commands.setmaxhealth.name",
    description = "@admin.commands.setmaxhealth.description",
    aliases     = { "maxhp" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:SetMaxHealth(amount)

        if ( target:Health() > amount ) then
            target:SetHealth(amount)
        end

        return marauth.language:Pack("admin.commands.setmaxhealth.set", target:Nick(), amount), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setarmor
-- ---------------------------------------------------------------------------
marauth.command:Add("setarmor", {
    displayName = "@admin.commands.setarmor.name",
    description = "@admin.commands.setarmor.description",
    aliases     = { "armour" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        if ( amount > target:GetMaxArmor() ) then
            target:SetMaxArmor(amount)
        end

        target:SetArmor(amount)
        target:Notify(marauth.language:Pack("admin.commands.setarmor.notify", amount), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setarmor.set", target:Nick(), amount), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setmaxarmor
-- ---------------------------------------------------------------------------
marauth.command:Add("setmaxarmor", {
    displayName = "@admin.commands.setmaxarmor.name",
    description = "@admin.commands.setmaxarmor.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 0, max = 100000, decimals = 0 },
    },
    OnRun = function(def, caller, target, amount)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:SetMaxArmor(amount)

        if ( target:Armor() > amount ) then
            target:SetArmor(amount)
        end

        return marauth.language:Pack("admin.commands.setmaxarmor.set", target:Nick(), amount), true
    end,
})
