--- Admin commands for the skill track: raw experience, levels, boosters and the banked bonus. Registered shared; `OnRun` runs server-side. Grants deliberately bypass the global rate and any booster the target holds, so the number typed is the number awarded.
---@realm shared

-- Resolves the target's character and the named skill together, since every command here needs both and refuses on the same two grounds. Immunity is not among them: `marauth.command:Run` gates every `MARAUTH_TYPE.player` argument of an admin-tier command before the handler is reached.
local function ResolveSkill(target, skillID)
    if ( !IsValid(target) ) then return nil, nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, nil, marauth.language:Pack("admin.commands.common.no_character") end

    local skill = marauth.progression.skill:Get(skillID)
    if ( !skill ) then
        local skills = marauth.progression.skill:GetAll()
        local ids = {}
        for i = 1, #skills do
            ids[#ids + 1] = skills[i].id
        end

        return nil, nil, marauth.language:Pack("admin.commands.skill.unknown", tostring(skillID), #ids > 0 and table.concat(ids, ", ") or "@admin.commands.skill.none")
    end

    return character, skill
end

-- ---------------------------------------------------------------------------
-- /giveskillxp
-- ---------------------------------------------------------------------------
marauth.command:Add("giveskillxp", {
    displayName     = "@admin.commands.giveskillxp.name",
    description     = "@admin.commands.giveskillxp.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, decimals = 0 },
    },
    OnRun = function(def, caller, target, skill, amount)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        local bSuccess, levelOrReason = character:GiveSkillXP(definition.id, amount, true)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.giveskillxp.failed", tostring(levelOrReason)) end

        target:Notify(marauth.language:Pack("admin.commands.giveskillxp.notify", amount, definition.name), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.giveskillxp.set", target:Nick(), amount, definition.id, levelOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setskillxp
-- ---------------------------------------------------------------------------
marauth.command:Add("setskillxp", {
    displayName     = "@admin.commands.setskillxp.name",
    description     = "@admin.commands.setskillxp.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.xp",     type = MARAUTH_TYPE.number, min = 0, decimals = 0 },
    },
    OnRun = function(def, caller, target, skill, xp)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        local bSuccess, levelOrReason = character:SetSkillXP(definition.id, xp)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.setskillxp.failed", tostring(levelOrReason)) end

        return marauth.language:Pack("admin.commands.setskillxp.set", definition.id, target:Nick(), character:GetSkillXP(definition.id), levelOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /setskilllevel
-- ---------------------------------------------------------------------------
marauth.command:Add("setskilllevel", {
    displayName     = "@admin.commands.setskilllevel.name",
    description     = "@admin.commands.setskilllevel.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.level",  type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
    },
    OnRun = function(def, caller, target, skill, level)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        local bSuccess, levelOrReason = character:SetSkillLevel(definition.id, level)
        if ( !bSuccess ) then return marauth.language:Pack("admin.commands.setskilllevel.failed", tostring(levelOrReason)) end

        return marauth.language:Pack("admin.commands.setskilllevel.set", definition.id, target:Nick(), levelOrReason), true
    end,
})

-- ---------------------------------------------------------------------------
-- /resetskill
-- ---------------------------------------------------------------------------
marauth.command:Add("resetskill", {
    displayName     = "@admin.commands.resetskill.name",
    description     = "@admin.commands.resetskill.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, skill)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        local previous = character:GetSkillXP(definition.id)

        marauth.progression:SetSkillXP(character, definition.id, 0)
        marauth.progression:SetBonus(character, definition.id, 0)
        marauth.progression:ClearBooster(character, definition.id)
        marauth.progression:Flush(character)

        target:Notify(marauth.language:Pack("admin.commands.resetskill.notify", definition.name), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.resetskill.set", definition.id, target:Nick(), previous)
    end,
})

-- ---------------------------------------------------------------------------
-- /skillbooster
-- ---------------------------------------------------------------------------
marauth.command:Add("skillbooster", {
    displayName     = "@admin.commands.skillbooster.name",
    description     = "@admin.commands.skillbooster.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target",     type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",      type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.multiplier", type = MARAUTH_TYPE.number, min = 1, max = 100, decimals = 2 },
        { name = "@admin.commands.arg.duration",   type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, skill, multiplier, duration)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        if ( multiplier <= 1 ) then return marauth.language:Pack("admin.commands.skillbooster.multiplier") end

        local seconds = marauth.util:ParseDuration(duration)
        if ( !seconds ) then return marauth.language:Pack("admin.commands.skillbooster.duration", tostring(duration)) end
        if ( seconds <= 0 ) then return marauth.language:Pack("admin.commands.skillbooster.permanent") end

        if ( !marauth.progression:ApplyBooster(character, definition.id, multiplier, seconds) ) then
            local current, currentEnd = marauth.progression.skill:GetBooster(character, definition.id)

            return marauth.language:Pack("admin.commands.skillbooster.stronger", target:Nick(), current, definition.name, marauth.util:FormatDuration(currentEnd - os.time()))
        end

        local applied, endTime = marauth.progression.skill:GetBooster(character, definition.id)

        target:Notify(marauth.language:Pack("admin.commands.skillbooster.notify", definition.name, applied, marauth.util:FormatTimestamp(endTime)), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.skillbooster.set", definition.id, target:Nick(), applied, marauth.util:FormatTimestamp(endTime))
    end,
})

-- ---------------------------------------------------------------------------
-- /clearskillbooster
-- ---------------------------------------------------------------------------
marauth.command:Add("clearskillbooster", {
    displayName     = "@admin.commands.clearskillbooster.name",
    description     = "@admin.commands.clearskillbooster.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, skill)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        if ( !marauth.progression:ClearBooster(character, definition.id) ) then
            return marauth.language:Pack("admin.commands.clearskillbooster.none", target:Nick(), definition.name)
        end

        return marauth.language:Pack("admin.commands.clearskillbooster.set", definition.id, target:Nick())
    end,
})

-- ---------------------------------------------------------------------------
-- /giveskillbonus
-- ---------------------------------------------------------------------------
marauth.command:Add("giveskillbonus", {
    displayName     = "@admin.commands.giveskillbonus.name",
    description     = "@admin.commands.giveskillbonus.description",
    category        = "@admin.shared.category.admin",
    bManagementOnly = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, decimals = 0 },
    },
    OnRun = function(def, caller, target, skill, amount)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        if ( amount == 0 ) then return marauth.language:Pack("admin.commands.giveskillbonus.zero") end

        if ( !marauth.progression:GiveBonus(character, definition.id, amount) ) then
            return marauth.language:Pack("admin.commands.giveskillbonus.failed")
        end

        local banked = marauth.progression.skill:GetBonus(character, definition.id)

        return marauth.language:Pack("admin.commands.giveskillbonus.set", target:Nick(), banked, definition.id)
    end,
})

-- ---------------------------------------------------------------------------
-- /skillinfo
-- ---------------------------------------------------------------------------
marauth.command:Add("skillinfo", {
    displayName     = "@admin.commands.skillinfo.name",
    description     = "@admin.commands.skillinfo.description",
    aliases         = { "checkskill" },
    category        = "@admin.shared.category.admin",
    bAdminOnly      = true,
    bIgnoreImmunity = true,
    arguments       = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.skill",  type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, skill)
        local character, definition, failure = ResolveSkill(target, skill)
        if ( !character ) then return failure end

        local level, into, needed = character:GetSkillProgress(definition.id)
        local maxLevel = marauth.progression.skill:GetMaxLevel(definition.id)

        local lines = { marauth.language:Get("admin.commands.skillinfo.header", target:Nick(), definition.name, definition.id) }
        lines[#lines + 1] = marauth.language:Get("admin.commands.skillinfo.rank", marauth.progression.skill:GetRankName(character, definition.id), level, maxLevel)
        lines[#lines + 1] = marauth.language:Get("admin.commands.skillinfo.total", character:GetSkillXP(definition.id), needed > 0 and marauth.language:Get("admin.commands.skillinfo.progress", into, needed) or marauth.language:Get("admin.commands.skillinfo.ceiling"))

        local multiplier, endTime = marauth.progression.skill:GetBooster(character, definition.id)
        if ( multiplier > 1 ) then
            lines[#lines + 1] = marauth.language:Get("admin.commands.skillinfo.booster", multiplier, marauth.util:FormatTimestamp(endTime))
        end

        local bonus = marauth.progression.skill:GetBonus(character, definition.id)
        if ( bonus > 0 ) then
            lines[#lines + 1] = marauth.language:Get("admin.commands.skillinfo.bonus", bonus)
        end

        local milestones = marauth.progression.skill:GetMilestones(definition.id)
        for i = 1, #milestones do
            local milestone = milestones[i]
            if ( milestone.bHidden or milestone.level <= level ) then continue end

            lines[#lines + 1] = marauth.language:Get("admin.commands.skillinfo.milestone", milestone.name, milestone.level)
            break
        end

        return table.concat(lines, "\n")
    end,
})
