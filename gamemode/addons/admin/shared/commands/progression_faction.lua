--- Admin commands for the faction experience track. Every command here takes an optional faction, defaulting to the one the target currently belongs to, because standing is stored per faction rather than per character: correcting the rank someone earned in a faction they have since left is the ordinary case, not the exotic one. Registered shared; `OnRun` runs server-side.
---@realm shared

-- Resolves the target's character and refuses with a sentence the caller can read. Immunity is not among them: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolveTarget(target)
    if ( !IsValid(target) ) then return nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, marauth.language:Pack("admin.commands.common.no_character") end

    return character
end

-- Lists the ids of the factions that actually level, so a mistyped one reports what was on offer rather than only that it was wrong.
local function ListFactionIDs()
    local ids = {}

    local factions = marauth.faction:GetAll()
    for i = 1, #factions do
        if ( !marauth.progression.faction:HasProgression(factions[i]) ) then continue end

        ids[#ids + 1] = tostring(factions[i].id)
    end

    if ( #ids == 0 ) then return "@admin.commands.factionxp.none" end

    return table.concat(ids, ", ")
end

-- Resolves the optional faction argument by index, exact id, or a case-insensitive substring of an id or name, matching how `/setcharfaction` reads the same argument. An empty argument means the faction the character is in right now.
local function ResolveFaction(character, needle)
    needle = isstring(needle) and string.Trim(needle) or ""

    if ( needle == "" ) then
        local current = marauth.faction:GetByIndex(character:GetFaction())
        if ( !istable(current) ) then return nil, marauth.language:Pack("admin.commands.factionxp.not_registered") end

        return current
    end

    local asNumber = tonumber(needle)
    if ( asNumber ) then
        local byIndex = marauth.faction:GetByIndex(asNumber)
        if ( istable(byIndex) ) then return byIndex end
    end

    local exact = marauth.faction:Get(needle)
    if ( istable(exact) ) then return exact end

    local lower = string.lower(needle)
    local factions = marauth.faction:GetAll()
    for i = 1, #factions do
        local faction = factions[i]
        local id = isstring(faction.id) and string.lower(faction.id) or ""
        local name = isstring(faction.name) and string.lower(faction.name) or ""

        if ( string.find(id, lower, 1, true) or string.find(name, lower, 1, true) ) then return faction end
    end

    return nil, marauth.language:Pack("admin.commands.factionxp.nomatch", needle, ListFactionIDs())
end

-- Turns a failed write into the sentence the caller reads, since "no progression" is a design decision worth naming and the rest are codes.
local function FailureText(faction, reason)
    if ( reason == MARAUTH_PROGRESSION_FAIL_NO_PROGRESSION ) then
        return marauth.language:Pack("admin.commands.factionxp.no_progression", faction.name or faction.id)
    end

    return marauth.language:Pack("admin.commands.factionxp.failed", tostring(reason))
end

local function SetFactionLevel(character, faction, level)
    if ( !marauth.progression.faction:HasProgression(faction) ) then
        return false, MARAUTH_PROGRESSION_FAIL_NO_PROGRESSION
    end

    level = math.Clamp(math.floor(level), 1, marauth.progression.faction:GetMaxLevel(faction))

    local xp = marauth.progression:TotalFactionXPForLevel(level, marauth.progression.faction:GetXPPerLevel(faction))

    return character:SetFactionXP(xp, faction)
end

-- ---------------------------------------------------------------------------
-- /givefactionxp
-- ---------------------------------------------------------------------------
marauth.command:Add("givefactionxp", {
    displayName     = "@admin.commands.givefactionxp.name",
    description     = "@admin.commands.givefactionxp.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",  type = MARAUTH_TYPE.number, decimals = 0 },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, amount, factionNeedle)
        local character, failure = ResolveTarget(target)
        if ( !character ) then return failure end

        local faction, refusal = ResolveFaction(character, factionNeedle)
        if ( !faction ) then return refusal end

        local bSuccess, levelOrReason = character:GiveFactionXP(amount, faction, true)
        if ( !bSuccess ) then return FailureText(faction, levelOrReason) end

        local label = faction.name or faction.id

        target:Notify(marauth.language:Pack("admin.commands.givefactionxp.notify", amount, label), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.givefactionxp.set", target:Nick(), amount, label, levelOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setfactionxp
-- ---------------------------------------------------------------------------
marauth.command:Add("setfactionxp", {
    displayName     = "@admin.commands.setfactionxp.name",
    description     = "@admin.commands.setfactionxp.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.xp",      type = MARAUTH_TYPE.number, min = 0, decimals = 0 },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, xp, factionNeedle)
        local character, failure = ResolveTarget(target)
        if ( !character ) then return failure end

        local faction, refusal = ResolveFaction(character, factionNeedle)
        if ( !faction ) then return refusal end

        local bSuccess, levelOrReason = character:SetFactionXP(xp, faction)
        if ( !bSuccess ) then return FailureText(faction, levelOrReason) end

        local label = faction.name or faction.id

        return marauth.language:Pack("admin.commands.setfactionxp.set", label, target:Nick(), character:GetFactionXP(faction), levelOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setfactionlevel
-- ---------------------------------------------------------------------------
marauth.command:Add("setfactionlevel", {
    displayName     = "@admin.commands.setfactionlevel.name",
    description     = "@admin.commands.setfactionlevel.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.level",   type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, level, factionNeedle)
        local character, failure = ResolveTarget(target)
        if ( !character ) then return failure end

        local faction, refusal = ResolveFaction(character, factionNeedle)
        if ( !faction ) then return refusal end

        local bSuccess, levelOrReason = SetFactionLevel(character, faction, level)
        if ( !bSuccess ) then return FailureText(faction, levelOrReason) end

        local label = faction.name or faction.id

        target:Notify(marauth.language:Pack("admin.commands.setfactionlevel.notify", label, levelOrReason), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.setfactionlevel.set", label, target:Nick(), levelOrReason), true
    end,
})

marauth.command:Add("givefactionlevel", {
    displayName     = "@admin.commands.givefactionlevel.name",
    description     = "@admin.commands.givefactionlevel.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",  type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, amount, factionNeedle)
        local character, failure = ResolveTarget(target)
        if ( !character ) then return failure end

        local faction, refusal = ResolveFaction(character, factionNeedle)
        if ( !faction ) then return refusal end

        local current = character:GetFactionLevel(faction)
        local bSuccess, levelOrReason = SetFactionLevel(character, faction, current + amount)
        if ( !bSuccess ) then return FailureText(faction, levelOrReason) end

        return marauth.language:Pack("admin.commands.givefactionlevel.set", target:Nick(), faction.name or faction.id, amount, levelOrReason), true
    end,
})

marauth.command:Add("takefactionlevel", {
    displayName     = "@admin.commands.takefactionlevel.name",
    description     = "@admin.commands.takefactionlevel.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",  type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.amount",  type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
        { name = "@admin.commands.arg.faction", type = MARAUTH_TYPE.text, optional = true },
    },
    OnRun = function(def, caller, target, amount, factionNeedle)
        local character, failure = ResolveTarget(target)
        if ( !character ) then return failure end

        local faction, refusal = ResolveFaction(character, factionNeedle)
        if ( !faction ) then return refusal end

        local current = character:GetFactionLevel(faction)
        local bSuccess, levelOrReason = SetFactionLevel(character, faction, current - amount)
        if ( !bSuccess ) then return FailureText(faction, levelOrReason) end

        return marauth.language:Pack("admin.commands.takefactionlevel.set", target:Nick(), faction.name or faction.id, amount, levelOrReason)
    end,
})
