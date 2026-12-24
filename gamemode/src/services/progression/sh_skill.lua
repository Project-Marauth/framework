--- Skill registry, milestone list and the shared read API. The framework ships no skills of its own: a schema registers whichever ones its content actually rewards, and every award point degrades to a no-op until it does. Writes are server-only and live in `sv_progression.lua`.
---@realm shared

local SKILL = marauth.progression.skill

-- Milestone kinds. A proficiency milestone is generated from the tier table and is shown before it is reached (as a placeholder), where an unlock comes from an item definition and only appears once earned.
local KIND_PROFICIENCY = "proficiency"
local KIND_UNLOCK = "unlock"

-- Sorts the display array by `order`, falling back to id so the result is stable across boots rather than depending on `pairs` iteration.
local function rebuildOrder()
    local sorted = {}
    for _, skill in pairs(SKILL.stored) do
        sorted[#sorted + 1] = skill
    end

    table.sort(sorted, function(a, b)
        if ( a.order == b.order ) then return a.id < b.id end

        return a.order < b.order
    end)

    SKILL.sorted = sorted
end

--- Registers a skill. Re-registering an existing id replaces the definition but keeps its milestone list, so a reloaded file takes effect without dropping the unlocks the item sweep already attached. Note that `name` is what a player reads and `id` is what config and commands use: they deliberately differ (the "Culinary Arts" skill is `cooking` everywhere in code), and mixing them up is the classic support ticket.
---@realm shared
---@param id string Skill id (lower_snake_case; this is what `ITEM.craftingSkill` and the staff commands take).
---@param data table `{ name?, title?, description?, order?, icon?, color?, maxLevel?, sources? }` where `title` is the practitioner noun ("Cook") the proficiency tier prefixes and `sources` is a list of short phrases naming the activities that raise it.
---@return boolean success
function SKILL:Register(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("[PROGRESSION] Skill Register: missing or invalid id")
        return false
    end

    if ( !istable(data) ) then data = {} end

    self.stored[id] = {
        id          = id,
        name        = isstring(data.name) and data.name or id,
        title       = isstring(data.title) and data.title or (isstring(data.name) and data.name or id),
        description = isstring(data.description) and data.description or "",
        order       = tonumber(data.order) or 50,
        icon        = data.icon,
        color       = IsColor(data.color) and data.color or MARAUTH_COLOR_GRAY_LIGHT,
        maxLevel    = tonumber(data.maxLevel),
        bConsolidate = data.bConsolidate != false,

        sources     = istable(data.sources) and data.sources or {},
    }

    self.milestones[id] = self.milestones[id] or {}

    rebuildOrder()

    return true
end

--- Resolves a skill definition by id.
---@realm shared
---@param id string
---@return table|nil skill
function SKILL:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.stored[id]
end

--- Returns every registered skill in display order. The array is rebuilt on registration, so callers may hold onto it for a frame but should not cache it across reloads.
---@realm shared
---@return table skills Array of skill definitions.
function SKILL:GetAll()
    return self.sorted
end

--- The ceiling for a specific skill, which is its own `maxLevel` or the global one.
---@realm shared
---@param id string
---@return number maxLevel
function SKILL:GetMaxLevel(id)
    local ceiling = marauth.progression:GetSkillCeiling()

    local skill = self:Get(id)
    if ( !skill or !skill.maxLevel ) then return ceiling end

    return math.Clamp(math.floor(skill.maxLevel), 1, ceiling)
end

--- Registers a milestone against a skill: a named thing that becomes true at a level. Re-registering the same `name` at the same level replaces it, so the item sweep is safe to re-run after a reload.
---@realm shared
---@param skillID string
---@param level number Level the milestone lands on.
---@param data table `{ name, description?, icon?, kind?, bHidden? }`.
---@return boolean success
function SKILL:AddMilestone(skillID, level, data)
    if ( !isstring(skillID) or skillID == "" ) then return false end
    if ( !istable(data) or !isstring(data.name) or data.name == "" ) then return false end

    level = math.max(0, math.floor(tonumber(level) or 0))

    local list = self.milestones[skillID] or {}
    self.milestones[skillID] = list

    local entry = {
        skillID     = skillID,
        level       = level,
        name        = data.name,
        description = isstring(data.description) and data.description or "",
        icon        = data.icon,
        kind        = isstring(data.kind) and data.kind or KIND_UNLOCK,
        bHidden     = data.bHidden == true,
    }

    for i = 1, #list do
        local existing = list[i]
        if ( existing.name == entry.name and existing.level == entry.level ) then
            list[i] = entry
            return true
        end
    end

    list[#list + 1] = entry

    table.sort(list, function(a, b)
        if ( a.level == b.level ) then
            if ( a.kind == b.kind ) then return a.name < b.name end

            return a.kind == KIND_PROFICIENCY
        end

        return a.level < b.level
    end)

    return true
end

--- Returns a skill's milestone list, ordered by level. The array is the live one, so treat it as read-only.
---@realm shared
---@param skillID string
---@return table milestones
function SKILL:GetMilestones(skillID)
    if ( !isstring(skillID) ) then return {} end

    return self.milestones[skillID] or {}
end

--- Returns the milestones that land exactly on `level`, which is what a level-up notification announces.
---@realm shared
---@param skillID string
---@param level number
---@return table milestones
function SKILL:GetMilestonesAt(skillID, level)
    level = math.floor(tonumber(level) or 0)

    local results = {}
    local list = self:GetMilestones(skillID)
    for i = 1, #list do
        if ( list[i].level == level and !list[i].bHidden ) then
            results[#results + 1] = list[i]
        end
    end

    return results
end

-- ---------------------------------------------------------------------------
-- Character reads
-- ---------------------------------------------------------------------------

--- Reads a character's raw experience in a skill. Unset reads as 0.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number xp
function SKILL:GetXP(character, id)
    if ( !istable(character) or !isstring(id) ) then return 0 end

    return math.max(0, tonumber(character:GetStoredSyncVar(MARAUTH_DATA_SKILL_PREFIX .. id, 0)) or 0)
end

--- Reads a character's level in a skill. Zero experience is level 1.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number level
function SKILL:GetLevel(character, id)
    return marauth.progression:LevelForXP(self:GetXP(character, id), self:GetMaxLevel(id))
end

--- Breaks a character's standing in a skill into the pieces a bar needs. See `marauth.progression:GetSkillProgress`.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number level
---@return number into
---@return number needed
---@return number fraction
function SKILL:GetProgress(character, id)
    return marauth.progression:GetSkillProgress(self:GetXP(character, id), self:GetMaxLevel(id))
end

--- The character's proficiency title in a skill ("Novice" through "Grandmaster").
---@realm shared
---@param character CHARACTER
---@param id string
---@return string tier
function SKILL:GetTierName(character, id)
    return marauth.progression:GetTierName(self:GetLevel(character, id))
end

--- The character's full rank in a skill, tier and practitioner noun together, e.g. "Journeyman Cook".
---@realm shared
---@param character CHARACTER
---@param id string
---@return string rank
function SKILL:GetRankName(character, id)
    local skill = self:Get(id)
    if ( !skill ) then return "" end

    return marauth.language:Get("progression.rank", self:GetTierName(character, id), skill.title)
end

--- Reads a character's active experience booster for a skill. An expired booster reads as no booster at all and is left in place for the next write to overwrite, so nothing has to sweep them.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number multiplier 1 when no booster is active.
---@return number endTime Absolute unix timestamp the booster lapses at, 0 when none.
function SKILL:GetBooster(character, id)
    if ( !istable(character) or !isstring(id) ) then return 1, 0 end

    local stored = character:GetStoredSyncVar(MARAUTH_DATA_SKILL_BOOST_PREFIX .. id, nil)
    if ( !istable(stored) ) then return 1, 0 end

    local endTime = tonumber(stored.endTime) or 0
    if ( endTime <= os.time() ) then return 1, 0 end

    return math.max(1, tonumber(stored.multiplier) or 1), endTime
end

--- Reads a character's banked flat bonus experience for a skill, which the next award into that skill consumes whole.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number amount
function SKILL:GetBonus(character, id)
    if ( !istable(character) or !isstring(id) ) then return 0 end

    return math.max(0, tonumber(character:GetStoredSyncVar(MARAUTH_DATA_SKILL_BONUS_PREFIX .. id, 0)) or 0)
end

--- Resolves the rate awards into a skill are scaled by: the global rate times the character's active booster. The server's `marauth.progression:GetXPMultiplier` starts from this and lets the `GetSkillXPMultiplier` hook override it, so a client estimate misses only what that server hook changes.
---@realm shared
---@param character CHARACTER
---@param id string
---@return number rate
function SKILL:GetRate(character, id)
    local rate = math.max(0, tonumber(MARAUTH_CONFIG_XP_MULTIPLIER) or 1)

    return rate * self:GetBooster(character, id)
end

--- Estimates what one award of raw experience pays a character after the rate, rounded down the way a crafting award is. Banked bonus experience is left out, since only the next award consumes it.
---@realm shared
---@param character CHARACTER
---@param id string
---@param amount number Raw experience, before the rate.
---@return number experience
function SKILL:EstimateAward(character, id, amount)
    amount = math.floor(tonumber(amount) or 0)
    if ( amount <= 0 ) then return 0 end

    return math.floor(amount * self:GetRate(character, id))
end

-- ---------------------------------------------------------------------------
-- Item integration
-- ---------------------------------------------------------------------------

--- Whether a character meets the skill requirement an item definition declares for crafting it. An item naming no skill is craftable by anyone, so this is safe to call unconditionally.
---@realm shared
---@param character CHARACTER
---@param definition table An item definition carrying `craftingSkill` / `craftingSkillLevel`.
---@return boolean bAllowed
---@return number requiredLevel 0 when the item declares no requirement.
---@return string|nil skillID
function SKILL:CanUseRecipe(character, definition)
    if ( !istable(definition) ) then return false, 0, nil end

    local skillID = definition.craftingSkill
    if ( !isstring(skillID) or skillID == "" ) then return true, 0, nil end

    local required = math.max(0, math.floor(tonumber(definition.craftingSkillLevel) or 0))
    if ( required <= 1 ) then return true, required, skillID end
    if ( !istable(character) ) then return false, required, skillID end

    return self:GetLevel(character, skillID) >= required, required, skillID
end

--- Registers the ten proficiency milestones for every skill, then sweeps the item registry for craftable definitions and registers an unlock milestone for each. This is the architectural point of the milestone list: a new crafting unlock is authored purely in the item file, by naming a `craftingSkill` and a `craftingSkillLevel`, and the gate, the experience award and the list entry all follow from it.
---@realm shared
function SKILL:RebuildMilestones()
    for i = 1, #self.sorted do
        local skill = self.sorted[i]
        local maxLevel = self:GetMaxLevel(skill.id)
        self.milestones[skill.id] = {}

        for tierIndex = 1, #MARAUTH_SKILL_TIERS do
            local level = marauth.progression:GetTierLevel(tierIndex)
            if ( level > maxLevel ) then continue end

            self:AddMilestone(skill.id, level, {
                name = marauth.language:Pack("progression.rank", MARAUTH_SKILL_TIERS[tierIndex], skill.title),
                kind = KIND_PROFICIENCY,
            })
        end
    end

    if ( !istable(marauth.item) or !istable(marauth.item.stored) ) then return end

    for _, definition in pairs(marauth.item.stored) do
        if ( definition.isBase ) then continue end
        if ( definition.hideMilestone ) then continue end

        local skillID = definition.craftingSkill
        if ( !isstring(skillID) or !self.stored[skillID] ) then continue end

        self:AddMilestone(skillID, math.floor(tonumber(definition.craftingSkillLevel) or 0), {
            name        = definition.name or definition.id,
            description = definition.description,
            kind        = KIND_UNLOCK,
        })
    end
end

hook.Add("OnSchemaLoaded", "marauth.progression.milestones", function()
    marauth.progression.skill:RebuildMilestones()
end)
