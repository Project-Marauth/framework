--- Practice and declining repeats, the read side. Skill awards bank as practice and become experience only when the character sleeps; crafting the same thing over and over pays less each time, recovering with time. The mutators are in `sv_practice.lua`.
---@realm shared

--- Whether awards into a skill bank as practice rather than paying at once.
---@realm shared
---@param skillID string
---@return boolean bUsesPractice
function marauth.progression:UsesPractice(skillID)
    if ( !MARAUTH_CONFIG_PRACTICE_ENABLED ) then return false end

    local skill = self.skill:Get(skillID)

    return skill != nil and skill.bConsolidate != false
end

--- Reads the practice a character holds in a skill and has not slept on yet.
---@realm shared
---@param character CHARACTER
---@param skillID string
---@return number practice
function marauth.progression:GetPractice(character, skillID)
    if ( !istable(character) or !isstring(skillID) ) then return 0 end

    return math.max(0, math.floor(tonumber(character:GetStoredSyncVar(MARAUTH_DATA_SKILL_PRACTICE_PREFIX .. skillID, 0)) or 0))
end

--- The most practice a character can hold in a skill: `MARAUTH_CONFIG_PRACTICE_CAP_LEVELS` times what their next level costs, never below `MARAUTH_CONFIG_PRACTICE_CAP_MIN`, then scaled by `MARAUTH_CONFIG_XP_MULTIPLIER`. Awards are scaled by that multiplier before they bank, so the cap is too, or a schema that raises the rate would fill the cap in proportionally fewer crafts.
---@realm shared
---@param character CHARACTER
---@param skillID string
---@return number cap
function marauth.progression:GetPracticeCap(character, skillID)
    local level = self.skill:GetLevel(character, skillID)
    local step = self:XPForLevel(math.min(level + 1, self.skill:GetMaxLevel(skillID)))
    local scale = math.max(0, tonumber(MARAUTH_CONFIG_PRACTICE_CAP_LEVELS) or 1.5)

    local rate = math.max(1, tonumber(MARAUTH_CONFIG_XP_MULTIPLIER) or 1)

    return math.floor(math.max(tonumber(MARAUTH_CONFIG_PRACTICE_CAP_MIN) or 2500, step * scale) * rate)
end

--- Names the family a recipe's repeats count against: its `repeatGroup` when the content set one (colour variants share it), otherwise its id.
---@realm shared
---@param recipe table
---@return string group
function marauth.progression:GetRepeatGroup(recipe)
    if ( !istable(recipe) ) then return "" end

    return tostring(recipe.repeatGroup or recipe.id or recipe.uniqueID or "")
end

--- Reads how many times in a row a character has made a craft family lately, after the count has recovered with time.
---@realm shared
---@param character CHARACTER
---@param group string
---@param now? number `os.time()`, for callers working through a batch.
---@return number count
function marauth.progression:GetRepeatCount(character, group, now)
    if ( !istable(character) or !isstring(group) or group == "" ) then return 0 end

    local stored = character:GetStoredSyncVar(MARAUTH_DATA_CRAFT_REPEAT_PREFIX .. group, nil)
    if ( !istable(stored) ) then return 0 end

    local recovery = math.max(1, tonumber(MARAUTH_CONFIG_CRAFT_REPEAT_RECOVERY) or 360)
    local elapsed = math.max(0, (now or os.time()) - (tonumber(stored.time) or 0))

    return math.max(0, (tonumber(stored.count) or 0) - math.floor(elapsed / recovery))
end

--- Whether a character has made something from this craft family before.
---@realm shared
---@param character CHARACTER
---@param group string
---@return boolean bKnown
function marauth.progression:HasMadeBefore(character, group)
    if ( !istable(character) or !isstring(group) or group == "" ) then return false end

    return character:GetStoredSyncVar(MARAUTH_DATA_CRAFT_KNOWN_PREFIX .. group, false) == true
end

--- What a character's next craft of a recipe pays as a share of its listed experience: the first ever pays `MARAUTH_CONFIG_CRAFT_FIRST_BONUS`, otherwise every recent repeat cuts it by `MARAUTH_CONFIG_CRAFT_REPEAT_DECAY` down to the floor.
---@realm shared
---@param character CHARACTER
---@param recipe table
---@param now? number
---@param count? number Repeat count to use instead of the stored one, for callers working through a batch.
---@param bKnown? boolean Whether it was made before, for callers working through a batch.
---@return number multiplier
---@return boolean bFirst
---@return number count The repeat count it was judged on.
function marauth.progression:GetCraftMultiplier(character, recipe, now, count, bKnown)
    local group = self:GetRepeatGroup(recipe)
    if ( bKnown == nil ) then bKnown = self:HasMadeBefore(character, group) end

    if ( !bKnown ) then
        return math.max(1, tonumber(MARAUTH_CONFIG_CRAFT_FIRST_BONUS) or 2), true, 0
    end

    count = count or self:GetRepeatCount(character, group, now)

    local decay = math.Clamp(tonumber(MARAUTH_CONFIG_CRAFT_REPEAT_DECAY) or 0.85, 0, 1)
    local floor = math.Clamp(tonumber(MARAUTH_CONFIG_CRAFT_REPEAT_FLOOR) or 0.25, 0, 1)

    return math.max(floor, decay ^ count), false, count
end
