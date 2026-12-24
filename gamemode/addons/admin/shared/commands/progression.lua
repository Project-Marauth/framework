--- Admin commands that read or wipe progression as a whole. The per-track mutators sit beside this file in `shared/commands/progression_skills.lua`, `shared/commands/progression_faction.lua` and `shared/commands/progression_points.lua`; what lives here either reports on all three tracks at once or clears all three at once. Registered shared; `OnRun` runs server-side.
---@realm shared

-- Resolves the target's character and refuses with a sentence the caller can read, since every command here needs the same checks first. Immunity is not among them: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolveTarget(caller, target)
    if ( !IsValid(target) ) then return nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, marauth.language:Pack("admin.commands.common.no_character") end

    return character
end

-- Renders a skill's active booster and banked bonus as a short suffix, so a readout says why someone is earning at twice the rate without the caller running a second command.
local function ModifierSuffix(character, skillID)
    local booster, bank = "", ""

    local multiplier, endTime = marauth.progression.skill:GetBooster(character, skillID)
    if ( multiplier > 1 ) then
        booster = marauth.language:Get("admin.commands.progression.booster", multiplier, marauth.util:FormatDuration(endTime - os.time()))
    end

    local bonus = marauth.progression.skill:GetBonus(character, skillID)
    if ( bonus > 0 ) then
        bank = marauth.language:Get("admin.commands.progression.bank", bonus)
    end

    return booster, bank
end

-- ---------------------------------------------------------------------------
-- /progression
-- ---------------------------------------------------------------------------
marauth.command:Add("progression", {
    displayName     = "@admin.commands.progression.name",
    description     = "@admin.commands.progression.description",
    aliases         = { "checkprogression" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        local character, failure = ResolveTarget(caller, target)
        if ( !character ) then return failure end

        local lines = { marauth.language:Get("admin.commands.progression.header", target:Nick(), character:GetName()) }

        local skills = marauth.progression.skill:GetAll()
        for i = 1, #skills do
            local id = skills[i].id
            local booster, bank = ModifierSuffix(character, id)
            lines[#lines + 1] = marauth.language:Get("admin.commands.progression.skill", skills[i].name, id, character:GetSkillLevel(id), character:GetSkillXP(id), booster, bank)
        end

        local faction = marauth.faction:GetByIndex(character:GetFaction())
        if ( istable(faction) and marauth.progression.faction:HasProgression(faction) ) then
            lines[#lines + 1] = marauth.language:Get("admin.commands.progression.faction", faction.name or faction.id, character:GetFactionLevel(faction), character:GetFactionXP(faction))
        end

        local pools = marauth.progression.points:GetAll()
        for i = 1, #pools do
            local id = pools[i].id
            local tier = character:GetPointTier(id)
            local tierText = tier and marauth.language:Get("admin.commands.progression.tier", tier.name) or ""
            lines[#lines + 1] = marauth.language:Get("admin.commands.progression.pool", pools[i].name, id, character:GetPoints(id), tierText)
        end

        return table.concat(lines, "\n")
    end,
})

-- ---------------------------------------------------------------------------
-- /progressiontracks
-- ---------------------------------------------------------------------------
marauth.command:Add("progressiontracks", {
    displayName     = "@admin.commands.progressiontracks.name",
    description     = "@admin.commands.progressiontracks.description",
    aliases         = { "skills", "pointpools" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    OnRun = function(def, caller)
        local lines = {}

        local skills = marauth.progression.skill:GetAll()
        if ( #skills > 0 ) then
            lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.skills")

            for i = 1, #skills do
                local skill = skills[i]
                lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.skill", skill.id, skill.name, marauth.progression.skill:GetMaxLevel(skill.id))
            end
        end

        local pools = marauth.progression.points:GetAll()
        if ( #pools > 0 ) then
            lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.pools")

            for i = 1, #pools do
                local pool = pools[i]
                local ceiling = pool.max > 0 and marauth.language:Get("admin.commands.progressiontracks.max", pool.max) or marauth.language:Get("admin.commands.progressiontracks.uncapped")
                lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.pool", pool.id, pool.name, ceiling, #pool.tiers)
            end
        end

        local factions = marauth.faction:GetAll()
        local bWritten = false
        for i = 1, #factions do
            local faction = factions[i]
            if ( !marauth.progression.faction:HasProgression(faction) ) then continue end

            if ( !bWritten ) then
                lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.factions")
                bWritten = true
            end

            lines[#lines + 1] = marauth.language:Get("admin.commands.progressiontracks.faction", tostring(faction.id), faction.name or faction.id, marauth.progression.faction:GetXPPerLevel(faction), marauth.progression.faction:GetMaxLevel(faction))
        end

        if ( #lines == 0 ) then return marauth.language:Pack("admin.commands.progressiontracks.none") end

        return table.concat(lines, "\n")
    end,
})

-- ---------------------------------------------------------------------------
-- /resetprogression
-- ---------------------------------------------------------------------------
marauth.command:Add("resetprogression", {
    displayName     = "@admin.commands.resetprogression.name",
    description     = "@admin.commands.resetprogression.description",
    aliases         = { "wipeprogression" },
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
    },
    OnRun = function(def, caller, target)
        local character, failure = ResolveTarget(caller, target)
        if ( !character ) then return failure end

        local skills = marauth.progression.skill:GetAll()
        for i = 1, #skills do
            local id = skills[i].id

            marauth.progression:SetSkillXP(character, id, 0)
            marauth.progression:SetBonus(character, id, 0)
            marauth.progression:ClearBooster(character, id)
        end

        local factions = marauth.faction:GetAll()
        for i = 1, #factions do
            if ( !marauth.progression.faction:HasProgression(factions[i]) ) then continue end

            marauth.progression:SetFactionXP(character, 0, factions[i])
        end

        local pools = marauth.progression.points:GetAll()
        for i = 1, #pools do
            marauth.progression:SetPoints(character, pools[i].id, 0)
        end

        marauth.progression:Flush(character)

        target:Notify(marauth.language:Pack("admin.commands.resetprogression.notify"), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.resetprogression.set", character:GetName())
    end,
})
