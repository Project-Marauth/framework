--- Prepares skill awards for inclusion in an inventory transaction without publishing uncommitted experience. A skill that uses practice banks the award as practice, capped, instead of paying it; `bImmediate` on an award pays it straight away. An award may carry `data`, extra `character.data` keys written in the same save and mirrored to the owner (crafting uses it for its repeat counts).
---@param character table Character receiving the awards.
---@param awards table Array of `{ skill, amount, bImmediate?, data? }` entries.
---@return table staged SQL statements and post-commit publisher.
function marauth.progression:StageSkillAwards(character, awards)
    local data = table.Copy(character.data or {})
    local changed = {}
    local previous = {}
    local previousLevels = {}
    local bonuses = {}
    local practice = {}
    local previousPractice = {}
    local extra = {}
    local bWrite = false

    for i = 1, #awards do
        local award = awards[i]

        for key, value in pairs(istable(award.data) and award.data or {}) do
            data[key] = value
            extra[key] = value
            bWrite = true
        end

        local skillID = award.skill
        local amount = math.floor(tonumber(award.amount) or 0)
        if ( !self.skill:Get(skillID) or amount <= 0 ) then continue end

        local key = MARAUTH_DATA_SKILL_PREFIX .. skillID
        local bonusKey = MARAUTH_DATA_SKILL_BONUS_PREFIX .. skillID

        if ( previous[skillID] == nil ) then
            previous[skillID] = self.skill:GetXP(character, skillID)
            previousLevels[skillID] = self.skill:GetLevel(character, skillID)
        end

        local bonus = math.max(0, tonumber(data[bonusKey]) or 0)
        amount = math.floor(amount * self:GetXPMultiplier(character, skillID, amount)) + bonus

        if ( bonus > 0 ) then
            data[bonusKey] = 0
            bonuses[skillID] = 0
        end

        bWrite = true

        if ( !award.bImmediate and self:UsesPractice(skillID) ) then
            local practiceKey = MARAUTH_DATA_SKILL_PRACTICE_PREFIX .. skillID
            if ( previousPractice[skillID] == nil ) then previousPractice[skillID] = self:GetPractice(character, skillID) end

            local value = math.min(self:GetPracticeCap(character, skillID), (tonumber(data[practiceKey]) or 0) + amount)
            data[practiceKey] = value
            practice[skillID] = value
            continue
        end

        local ceiling = self:TotalXPForLevel(self.skill:GetMaxLevel(skillID))
        local xp = math.Clamp((tonumber(data[key]) or 0) + amount, 0, ceiling)
        data[key] = xp
        changed[skillID] = xp
    end

    local statements = {}
    if ( bWrite ) then
        statements[1] = {
            sql = "UPDATE " .. marauth.database:Table("characters") .. " SET data = ? WHERE id = ?",
            parameters = { marauth.util:EncodeJSON(data), character:GetID() },
        }
    end

    local function publish()
        character.data = character.data or {}
        for skillID, xp in pairs(changed) do character.data[MARAUTH_DATA_SKILL_PREFIX .. skillID] = xp end
        for skillID in pairs(bonuses) do character.data[MARAUTH_DATA_SKILL_BONUS_PREFIX .. skillID] = 0 end
        for skillID, value in pairs(practice) do character.data[MARAUTH_DATA_SKILL_PRACTICE_PREFIX .. skillID] = value end
        for key, value in pairs(extra) do character.data[key] = value end
        if ( !bWrite ) then return end

        local client = character:GetPlayer()
        if ( IsValid(client) and client:GetCharacter() == character ) then
            marauth.progression:Push(character, { skills = changed, bonuses = bonuses, practice = practice, data = extra })
        end

        for skillID, value in pairs(practice) do
            hook.Run("OnSkillPracticeChanged", character, skillID, value, previousPractice[skillID])
        end

        for skillID, xp in pairs(changed) do
            hook.Run("OnSkillXPChanged", character, skillID, xp, previous[skillID])
            if ( bonuses[skillID] != nil ) then hook.Run("OnSkillBonusChanged", character, skillID, 0) end
            local level = marauth.progression.skill:GetLevel(character, skillID)
            if ( level != previousLevels[skillID] ) then
                hook.Run("OnSkillLevelUp", character, skillID, level, previousLevels[skillID])

                for step = previousLevels[skillID] + 1, level do
                    local milestones = marauth.progression.skill:GetMilestonesAt(skillID, step)
                    for j = 1, #milestones do hook.Run("OnSkillMilestoneReached", character, skillID, milestones[j]) end
                end
            end
        end
    end

    return { statements = statements, publish = publish }
end

--- Prepares one skill award for atomic publication.
---@param character table Character receiving experience.
---@param skillID string Registered skill id.
---@param amount number Raw experience.
---@return table staged Atomic award.
function marauth.progression:StageSkillAward(character, skillID, amount)
    return self:StageSkillAwards(character, { { skill = skillID, amount = amount } })
end

--- Prepares all crafting rewards in a claim against one character snapshot. Each craft pays its listed experience times its repeat multiplier (`GetCraftMultiplier`), worked through the batch in order, so the fifth identical craft in one claim pays like the fifth in a row; the repeat counts and first-craft marks are saved with it.
---@param character table Character claiming output.
---@param definitions table Recipe snapshots declaring craftingSkill and craftingXP, and `recipeID` when they came from a crafting job.
---@return table staged Atomic award.
function marauth.progression:StageCraftAwards(character, definitions)
    local awards = {}
    local counts, known = {}, {}
    local now = os.time()

    for i = 1, #definitions do
        local definition = definitions[i]
        local amount = tonumber(definition.craftingXP or definition.xp) or 0
        local recipe = definition.recipeID and marauth.crafting and marauth.crafting.GetRecipe and marauth.crafting:GetRecipe(definition.recipeID)
        local award = { skill = definition.craftingSkill or definition.skill, amount = amount }

        if ( recipe ) then
            local group = self:GetRepeatGroup(recipe)
            if ( counts[group] == nil ) then
                counts[group] = self:GetRepeatCount(character, group, now)
                known[group] = self:HasMadeBefore(character, group)
            end

            local multiplier = self:GetCraftMultiplier(character, recipe, now, counts[group], known[group])
            award.amount = math.floor(amount * multiplier)

            counts[group] = counts[group] + 1
            known[group] = true
            award.data = {
                [MARAUTH_DATA_CRAFT_REPEAT_PREFIX .. group] = { count = counts[group], time = now },
                [MARAUTH_DATA_CRAFT_KNOWN_PREFIX .. group] = true,
            }
        end

        awards[#awards + 1] = award
    end

    return self:StageSkillAwards(character, awards)
end

--- Prepares one crafting reward without publishing it before the claim commits.
---@param character table Character claiming output.
---@param definition table Recipe reward snapshot.
---@return table staged Atomic award.
function marauth.progression:StageCraftAward(character, definition)
    return self:StageCraftAwards(character, { definition })
end
