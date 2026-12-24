--- Admin commands for managing a player's weapons and ammunition. Registered shared; `OnRun` runs server-side.
---@realm shared

-- The base unarmed SWEP every player carries. Kept here so a full strip can leave the player with just their hands, matching the spawn loadout.
local HANDS_CLASS = "marauth_hands"

-- ---------------------------------------------------------------------------
-- /giveweapon
-- ---------------------------------------------------------------------------
marauth.command:Add("giveweapon", {
    displayName     = "@admin.commands.giveweapon.name",
    description     = "@admin.commands.giveweapon.description",
    aliases         = { "give" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.class",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, class)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        if ( !weapons.GetStored(class) and !string.StartWith(class, "weapon_") ) then
            return marauth.language:Pack("admin.commands.giveweapon.unknown", class)
        end

        local weapon = target:Give(class)
        if ( !IsValid(weapon) ) then return marauth.language:Pack("admin.commands.giveweapon.failed", class) end

        target:SelectWeapon(class)
        target:Notify(marauth.language:Pack("admin.commands.giveweapon.notify", class), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.giveweapon.set", target:Nick(), class), true
    end,
})

-- ---------------------------------------------------------------------------
-- /stripweapon - remove a single named weapon
-- ---------------------------------------------------------------------------
marauth.command:Add("stripweapon", {
    displayName = "@admin.commands.stripweapon.name",
    description = "@admin.commands.stripweapon.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.class",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, class)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( !target:HasWeapon(class) ) then return marauth.language:Pack("admin.commands.stripweapon.missing", target:Nick(), class) end

        target:StripWeapon(class)

        return marauth.language:Pack("admin.commands.stripweapon.set", class, target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /stripweapons - remove everything and leave only hands
-- ---------------------------------------------------------------------------
marauth.command:Add("stripweapons", {
    displayName = "@admin.commands.stripweapons.name",
    description = "@admin.commands.stripweapons.description",
    aliases     = { "stripall" },
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:StripWeapons()
        target:Give(HANDS_CLASS)
        target:SelectWeapon(HANDS_CLASS)
        target:Notify(marauth.language:Pack("admin.commands.stripweapons.notify"), MARAUTH_TYPE_WARNING)

        return marauth.language:Pack("admin.commands.stripweapons.set", target:Nick()), true
    end,
})

-- ---------------------------------------------------------------------------
-- /giveammo
-- ---------------------------------------------------------------------------
marauth.command:Add("giveammo", {
    displayName     = "@admin.commands.giveammo.name",
    description     = "@admin.commands.giveammo.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.type",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, max = 10000, decimals = 0 },
    },
    OnRun = function(def, caller, target, ammoType, amount)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end
        if ( game.GetAmmoID(ammoType) < 0 ) then return marauth.language:Pack("admin.commands.giveammo.invalid", ammoType) end

        target:GiveAmmo(amount, ammoType, true)

        return marauth.language:Pack("admin.commands.giveammo.set", target:Nick(), amount, ammoType), true
    end,
})

-- ---------------------------------------------------------------------------
-- /stripammo - remove all ammo
-- ---------------------------------------------------------------------------
marauth.command:Add("stripammo", {
    displayName = "@admin.commands.stripammo.name",
    description = "@admin.commands.stripammo.description",
    category    = "@admin.shared.category.admin",
    bAdminOnly  = true,
    arguments   = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.common.target") end

        target:StripAmmo()
        target:Notify(marauth.language:Pack("admin.commands.stripammo.notify"), MARAUTH_TYPE_WARNING)

        return marauth.language:Pack("admin.commands.stripammo.set", target:Nick()), true
    end,
})
