--- The two experience curves. Pure math: no character state, no networking, no side effects beyond the threshold table built once at load. Skills grow exponentially and faction standing grows linearly, which is the whole difference between a long-term character investment and a rank you are expected to reach in ordinary play.
---@realm shared

-- Cumulative experience required to reach each level, indexed by level, so `thresholds[50]` is the total a skill must hold to read as level 50. Built once because the per-level cost is an exponential and resolving a level from raw experience is a hot read: every card draw, every award, every requirement row.
local function buildThresholds()
    local maxLevel = math.max(2, math.floor(tonumber(MARAUTH_CONFIG_SKILL_MAX_LEVEL) or 99))
    local base = tonumber(MARAUTH_SKILL_BASE_COST) or 83
    local growth = tonumber(MARAUTH_SKILL_GROWTH) or 1.07

    local thresholds = { [1] = 0 }
    local total = 0

    for level = 2, maxLevel do
        total = total + math.floor(base * growth ^ (level - 2))
        thresholds[level] = total
    end

    marauth.progression.thresholds = thresholds
end

buildThresholds()

-- A schema is free to retune the ceiling in its own config, which runs after this file did, so the table is rebuilt once the schema has had its say. Cheap enough to do unconditionally rather than diffing the constant.
hook.Add("OnSchemaLoaded", "marauth.progression.curve", function()
    buildThresholds()
end)

--- The highest level any skill can reach, i.e. the level the threshold table was built up to. A skill may cap itself lower with `maxLevel`, never higher.
---@realm shared
---@return number maxLevel
function marauth.progression:GetSkillCeiling()
    return #self.thresholds
end

--- Total experience a skill must hold to read as `level`. Level 1 costs nothing; anything past the ceiling clamps to the ceiling's total.
---@realm shared
---@param level number
---@return number totalXP
function marauth.progression:TotalXPForLevel(level)
    level = math.Clamp(math.floor(tonumber(level) or 1), 1, self:GetSkillCeiling())

    return self.thresholds[level] or 0
end

--- Experience cost of the single step into `level`, i.e. what the level immediately below it must earn to get there. Returns 0 for level 1, which nothing has to be earned to reach.
---@realm shared
---@param level number
---@return number cost
function marauth.progression:XPForLevel(level)
    level = math.floor(tonumber(level) or 1)
    if ( level <= 1 ) then return 0 end

    return self:TotalXPForLevel(level) - self:TotalXPForLevel(level - 1)
end

--- Resolves raw experience to a level. Zero experience is level 1, never level 0: a character who has never touched a skill is a novice at it, not absent from it.
---@realm shared
---@param xp number
---@param maxLevel? number Optional ceiling, for a skill that caps below the global one.
---@return number level
function marauth.progression:LevelForXP(xp, maxLevel)
    xp = math.max(0, tonumber(xp) or 0)

    local ceiling = self:GetSkillCeiling()
    maxLevel = math.Clamp(math.floor(tonumber(maxLevel) or ceiling), 1, ceiling)

    local low, high = 1, maxLevel
    while ( low < high ) do
        local middle = math.floor((low + high + 1) * 0.5)

        if ( self.thresholds[middle] <= xp ) then
            low = middle
        else
            high = middle - 1
        end
    end

    return low
end

--- Breaks raw experience into everything a bar needs to draw: the level it represents, how far into that level it sits, what the step into the next level costs, and the 0-1 fraction between them. At the ceiling `needed` is 0 and `fraction` is 1.
---@realm shared
---@param xp number
---@param maxLevel? number Optional ceiling, for a skill that caps below the global one.
---@return number level
---@return number into Experience earned since reaching `level`.
---@return number needed Experience the step into the next level costs, 0 at the ceiling.
---@return number fraction Progress toward the next level, 0-1.
function marauth.progression:GetSkillProgress(xp, maxLevel)
    xp = math.max(0, tonumber(xp) or 0)

    local level = self:LevelForXP(xp, maxLevel)
    local ceiling = math.Clamp(math.floor(tonumber(maxLevel) or self:GetSkillCeiling()), 1, self:GetSkillCeiling())
    if ( level >= ceiling ) then return level, 0, 0, 1 end

    local into = xp - self:TotalXPForLevel(level)
    local needed = self:XPForLevel(level + 1)
    if ( needed <= 0 ) then return level, into, 0, 1 end

    return level, into, needed, math.Clamp(into / needed, 0, 1)
end

--- The 1-based proficiency tier a level falls in, one tier per `MARAUTH_CONFIG_SKILL_TIER_STEP` levels and never past the last named tier.
---@realm shared
---@param level number
---@return number tierIndex
function marauth.progression:GetTierIndex(level)
    local step = math.max(1, math.floor(tonumber(MARAUTH_CONFIG_SKILL_TIER_STEP) or 10))
    local index = math.floor(math.max(0, math.floor(tonumber(level) or 1)) / step) + 1

    return math.Clamp(index, 1, #MARAUTH_SKILL_TIERS)
end

--- The proficiency title for a level ("Novice" through "Grandmaster"). Paired with a skill's `title` this is what a card shows as a rank, e.g. "Journeyman Cook".
---@realm shared
---@param level number
---@return string tier
function marauth.progression:GetTierName(level)
    return marauth.language:Translate(MARAUTH_SKILL_TIERS[self:GetTierIndex(level)] or MARAUTH_SKILL_TIERS[1])
end

--- The first level of a 1-based proficiency tier, which is the level that tier unlocks at.
---@realm shared
---@param tierIndex number
---@return number level
function marauth.progression:GetTierLevel(tierIndex)
    local step = math.max(1, math.floor(tonumber(MARAUTH_CONFIG_SKILL_TIER_STEP) or 10))

    return math.max(0, math.floor(tonumber(tierIndex) or 1) - 1) * step
end

--- Total faction experience required to reach `level` at a given per-level cost. The faction curve is linear, so the total is the arithmetic series `xpPerLevel * (2 + 3 + ... + level)`: level 2 costs one step, level 3 costs one and a half, and so on with no wall at the top.
---@realm shared
---@param level number
---@param xpPerLevel number
---@return number totalXP
function marauth.progression:TotalFactionXPForLevel(level, xpPerLevel)
    level = math.max(1, math.floor(tonumber(level) or 1))
    xpPerLevel = math.max(0, tonumber(xpPerLevel) or 0)

    return math.floor(xpPerLevel * ((level * (level + 1) * 0.5) - 1))
end

--- Experience the single step into `level` costs at a given per-level cost.
---@realm shared
---@param level number
---@param xpPerLevel number
---@return number cost
function marauth.progression:FactionXPForLevel(level, xpPerLevel)
    level = math.floor(tonumber(level) or 1)
    if ( level <= 1 ) then return 0 end

    return math.max(0, math.floor(tonumber(xpPerLevel) or 0)) * level
end

--- Resolves raw faction experience to a level. Inverts the arithmetic series directly rather than walking it, which is exact for every value the series can produce.
---@realm shared
---@param xp number
---@param xpPerLevel number
---@param maxLevel number
---@return number level
function marauth.progression:FactionLevelForXP(xp, xpPerLevel, maxLevel)
    xp = math.max(0, tonumber(xp) or 0)
    xpPerLevel = tonumber(xpPerLevel) or 0
    maxLevel = math.max(1, math.floor(tonumber(maxLevel) or 1))

    if ( xpPerLevel <= 0 ) then return 1 end

    local steps = (xp / xpPerLevel) + 1
    local level = math.floor((-1 + math.sqrt(1 + 8 * steps)) * 0.5)

    return math.Clamp(level, 1, maxLevel)
end
