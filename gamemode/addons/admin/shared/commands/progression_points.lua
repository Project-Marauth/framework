--- Admin commands for point pools: the clamped balances a schema registers for loyalty, rank currency or an augmentation budget. Registered shared; `OnRun` runs server-side. Every write goes through the service rather than the stored key, so the tier hook and the save policy still run.
---@realm shared

-- Resolves the target's character and the named pool together, since every command here needs both and refuses on the same two grounds. Immunity is not among them: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolvePool(target, poolID)
    if ( !IsValid(target) ) then return nil, nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, nil, marauth.language:Pack("admin.commands.common.no_character") end

    local pool = marauth.progression.points:Get(poolID)
    if ( !pool ) then
        local pools = marauth.progression.points:GetAll()
        local ids = {}
        for i = 1, #pools do
            ids[#ids + 1] = pools[i].id
        end

        return nil, nil, marauth.language:Pack("admin.commands.pool.unknown", tostring(poolID), #ids > 0 and table.concat(ids, ", ") or "@admin.commands.pool.none")
    end

    return character, pool
end

-- Names the tier a balance now falls in, or nil for a pool without tiers, which is a plain counter.
local function TierName(character, poolID)
    local tier = character:GetPointTier(poolID)
    if ( !istable(tier) ) then return nil end

    return tier.name
end

-- Resolves a tier inside a pool by id, by name, or by its 1-based position, so a caller can name the rung rather than look up the number behind it.
local function ResolveTier(pool, needle)
    needle = string.lower(string.Trim(tostring(needle)))

    local asNumber = tonumber(needle)
    if ( asNumber and pool.tiers[asNumber] ) then return pool.tiers[asNumber] end

    for i = 1, #pool.tiers do
        local tier = pool.tiers[i]
        if ( string.lower(tier.id) == needle or string.lower(tier.name) == needle ) then return tier end
    end

    for i = 1, #pool.tiers do
        local tier = pool.tiers[i]
        if ( string.find(string.lower(tier.name), needle, 1, true) ) then return tier end
    end

    return nil
end

-- Lists a pool's tiers with the balance each one starts at, which is the answer a caller who mistyped a tier actually wants.
local function ListTiers(pool)
    if ( #pool.tiers == 0 ) then return marauth.language:Pack("admin.commands.pool.no_tiers", pool.name) end

    local labels = {}
    for i = 1, #pool.tiers do
        labels[#labels + 1] = pool.tiers[i].id .. " (" .. pool.tiers[i].threshold .. ")"
    end

    return marauth.language:Pack("admin.commands.pool.tiers", pool.name, table.concat(labels, ", "))
end

-- ---------------------------------------------------------------------------
-- /givepoints
-- ---------------------------------------------------------------------------
marauth.command:Add("givepoints", {
    displayName     = "@admin.commands.givepoints.name",
    description     = "@admin.commands.givepoints.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.pool",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, decimals = 0 },
    },
    OnRun = function(def, caller, target, pool, amount)
        local character, definition, failure = ResolvePool(target, pool)
        if ( !character ) then return failure end

        if ( amount == 0 ) then return marauth.language:Pack("admin.commands.pool.zero") end

        local bSuccess, valueOrReason

        if ( amount > 0 ) then
            bSuccess, valueOrReason = character:GivePoints(definition.id, amount)
        else
            bSuccess, valueOrReason = character:TakePoints(definition.id, -amount)
        end

        if ( !bSuccess ) then
            if ( valueOrReason == MARAUTH_PROGRESSION_FAIL_NOT_ENOUGH ) then
                return marauth.language:Pack("admin.commands.pool.only", target:Nick(), character:GetPoints(definition.id), definition.name)
            end

            return marauth.language:Pack("admin.commands.pool.failed", tostring(valueOrReason))
        end

        local tierName = TierName(character, definition.id)
        if ( tierName ) then
            return marauth.language:Pack("admin.commands.pool.set_tier", definition.name, target:Nick(), valueOrReason, tierName), true
        end

        return marauth.language:Pack("admin.commands.pool.set", definition.name, target:Nick(), valueOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /takepoints
-- ---------------------------------------------------------------------------
marauth.command:Add("takepoints", {
    displayName     = "@admin.commands.takepoints.name",
    description     = "@admin.commands.takepoints.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.pool",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
    },
    OnRun = function(def, caller, target, pool, amount)
        local character, definition, failure = ResolvePool(target, pool)
        if ( !character ) then return failure end

        local bSuccess, valueOrReason = character:TakePoints(definition.id, amount)
        if ( !bSuccess ) then
            if ( valueOrReason == MARAUTH_PROGRESSION_FAIL_NOT_ENOUGH ) then
                return marauth.language:Pack("admin.commands.pool.only", target:Nick(), character:GetPoints(definition.id), definition.name)
            end

            return marauth.language:Pack("admin.commands.pool.failed", tostring(valueOrReason))
        end

        local tierName = TierName(character, definition.id)
        if ( tierName ) then
            return marauth.language:Pack("admin.commands.pool.took_tier", amount, definition.name, target:Nick(), valueOrReason, tierName)
        end

        return marauth.language:Pack("admin.commands.pool.took", amount, definition.name, target:Nick(), valueOrReason)
    end,
})

-- ---------------------------------------------------------------------------
-- /setpoints
-- ---------------------------------------------------------------------------
marauth.command:Add("setpoints", {
    displayName     = "@admin.commands.setpoints.name",
    description     = "@admin.commands.setpoints.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.pool",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.value",  type = MARAUTH_TYPE.number, min = 0, decimals = 0 },
    },
    OnRun = function(def, caller, target, pool, value)
        local character, definition, failure = ResolvePool(target, pool)
        if ( !character ) then return failure end

        local bSuccess, valueOrReason = character:SetPoints(definition.id, value)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.pool.set_failed", tostring(valueOrReason)) end

        local tierName = TierName(character, definition.id)
        if ( tierName ) then
            return marauth.language:Pack("admin.commands.pool.set_tier", definition.name, target:Nick(), valueOrReason, tierName), true
        end

        return marauth.language:Pack("admin.commands.pool.set", definition.name, target:Nick(), valueOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setpointtier
-- ---------------------------------------------------------------------------
marauth.command:Add("setpointtier", {
    displayName     = "@admin.commands.setpointtier.name",
    description     = "@admin.commands.setpointtier.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.pool",   type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.tier",   type = MARAUTH_TYPE.text   },
    },
    OnRun = function(def, caller, target, pool, tier)
        local character, definition, failure = ResolvePool(target, pool)
        if ( !character ) then return failure end

        local entry = ResolveTier(definition, tier)
        if ( !istable(entry) ) then return ListTiers(definition) end

        local bSuccess, valueOrReason = character:SetPoints(definition.id, entry.threshold)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.pool.set_failed", tostring(valueOrReason)) end

        target:Notify(marauth.language:Pack("admin.commands.setpointtier.notify", definition.name, entry.name), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setpointtier.set", definition.name, target:Nick(), entry.name, valueOrReason), true
    end,
})
