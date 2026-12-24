--- Safezone effect: flags occupants as protected and blocks combat actions while they remain inside the zone.
marauth.zone.effects:Register("safezone", {
    --- Marks the player as inside a safezone when they enter.
    ---@realm shared
    ---@param client Player The player entering the zone.
    ---@param zone table The zone definition being entered.
    ---@param params table Effect parameters supplied by the zone definition.
    OnEnter = function(client, zone, params)
        if ( SERVER ) then
            client:SetSyncVar("zone.safezone", true)
        end
    end,

    --- Clears the safezone flag when the player leaves.
    ---@realm shared
    ---@param client Player The player exiting the zone.
    ---@param zone table The zone definition being exited.
    ---@param params table Effect parameters supplied by the zone definition.
    OnExit = function(client, zone, params)
        if ( SERVER ) then
            client:SetSyncVar("zone.safezone", false)
        end
    end,
})

if ( SERVER ) then
    hook.Add("EntityTakeDamage", "marauth.zone.safezone", function(target, dmg)
        if ( !IsValid(target) or !target:IsPlayer() ) then return end
        if ( !target:GetSyncVar("zone.safezone", false) ) then return end

        local attacker = dmg:GetAttacker()
        if ( IsValid(attacker) and attacker == target ) then return end

        dmg:SetDamage(0)

        return true
    end)

    hook.Add("PlayerSwitchWeapon", "marauth.zone.safezone", function(client, _, newWep)
        if ( !IsValid(newWep) ) then return end
        if ( !client:GetSyncVar("zone.safezone", false) ) then return end
        if ( MARAUTH_ZONE_SAFE_WEAPON_WHITELIST[newWep:GetClass()] ) then return end

        return true
    end)

    hook.Add("PlayerCanPickupWeapon", "marauth.zone.safezone", function(client, wep)
        if ( !IsValid(wep) ) then return end
        if ( !client:GetSyncVar("zone.safezone", false) ) then return end
        if ( MARAUTH_ZONE_SAFE_WEAPON_WHITELIST[wep:GetClass()] ) then return end

        return false
    end)
end
