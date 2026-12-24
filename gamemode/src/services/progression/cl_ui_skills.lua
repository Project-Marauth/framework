--- The Skills view of the Progression tab: every skill with its level and the bar toward the next, and a detail that names the title held, what raises the skill, and every milestone it unlocks, reached ones marked and the next one called out.
---@realm client

local ui = marauth.progression.ui

local VIEW = {
    id = "skills",
    title = "@progression.skills.title",
    order = 20,
    emptyTitle = "@progression.skills.empty.title",
    emptyBody = "@progression.skills.empty.body",
    pickTitle = "@progression.skills.pick.title",
    pickBody = "@progression.skills.pick.body",
}

--- Whether the schema registered any skill.
---@realm client
---@return boolean
function VIEW:IsAvailable()
    return marauth.progression.skill:GetAll()[1] != nil
end

--- The short line a skill's row and detail share about an active booster or banked bonus, or nil.
---@realm client
---@param character table
---@param skill table
---@return string|nil
function VIEW:GetBoostText(character, skill)
    local multiplier = marauth.progression.skill:GetBooster(character, skill.id)
    if ( multiplier > 1 ) then return marauth.language:Get("progression.boost.multiplier", multiplier) end

    local bonus = marauth.progression.skill:GetBonus(character, skill.id)
    if ( bonus > 0 ) then return marauth.language:Get("progression.boost.bonus", ui.Number(bonus)) end

    return nil
end

--- One section listing every skill, its trailing count the character's total level across them.
---@realm client
---@param character table
---@return table groups
function VIEW:GetGroups(character)
    local skills = marauth.progression.skill:GetAll()
    local entries = {}
    local total = 0

    for i = 1, #skills do
        local skill = skills[i]
        local level, _, _, fraction = marauth.progression.skill:GetProgress(character, skill.id)
        local boost = self:GetBoostText(character, skill)

        total = total + level

        entries[#entries + 1] = {
            id = skill.id,
            primary = marauth.language:Translate(skill.name),
            secondary = marauth.progression.skill:GetRankName(character, skill.id),
            meta = marauth.language:Get("progression.level.short", level),
            fraction = fraction,
            lineColor = skill.color,
            icon = skill.icon,
            tag = boost and { text = boost, accent = MARAUTH_COLOR_SUCCESS } or nil,
        }
    end

    return { { title = marauth.language:Get("progression.skills.title"), trailing = marauth.language:Get("progression.total", total), entries = entries } }
end

--- Builds a skill's detail: heading with the level, the bar to the next level, standing, practice hints and the milestone ladder.
---@realm client
---@param detail Panel
---@param character table
---@param skillID string
function VIEW:BuildDetail(detail, character, skillID)
    local skill = marauth.progression.skill:Get(skillID)
    if ( !istable(skill) ) then
        detail:Empty(marauth.language:Get("progression.skill.unavailable.title"), marauth.language:Get("progression.skill.unavailable.body"))
        return
    end

    local level, into, needed, fraction = marauth.progression.skill:GetProgress(character, skill.id)

    ui.Heading(detail, marauth.language:Translate(skill.name), marauth.progression.skill:GetRankName(character, skill.id), level, marauth.language:Get("progression.level.caption"), skill.color)

    if ( isstring(skill.description) and skill.description != "" ) then
        detail:Body(marauth.language:Translate(skill.description))
    end

    if ( needed > 0 ) then
        ui.Rail(detail, "skills.rail." .. skill.id, fraction, marauth.language:Get("progression.rail.next", level + 1), marauth.language:Get("progression.fraction", ui.Number(into), ui.Number(needed)), skill.color)
    else
        ui.Rail(detail, "skills.rail." .. skill.id, 1, marauth.language:Get("progression.rail.mastered"), marauth.language:Get("progression.level", level), skill.color)
    end

    self:AddStanding(detail, character, skill, level)
    self:AddSources(detail, skill)
    self:AddMilestones(detail, character, skill, level)
end

--- Adds the standing lines: total experience, the next title, and any booster or banked bonus.
---@realm client
---@param detail Panel
---@param character table
---@param skill table
---@param level number
function VIEW:AddStanding(detail, character, skill, level)
    detail:Section(marauth.language:Get("progression.section.standing"))

    detail:Detail(marauth.language:Get("progression.detail.experience"), ui.Number(marauth.progression.skill:GetXP(character, skill.id)))

    local tierIndex = marauth.progression:GetTierIndex(level)
    local nextTier = MARAUTH_SKILL_TIERS[tierIndex + 1]
    local nextLevel = nextTier and marauth.progression:GetTierLevel(tierIndex + 1) or nil

    if ( nextTier and nextLevel and nextLevel <= marauth.progression.skill:GetMaxLevel(skill.id) ) then
        detail:Detail(marauth.language:Get("progression.detail.nexttitle"), marauth.language:Get("progression.nexttitle", marauth.language:Translate(nextTier), skill.title, nextLevel))
    else
        detail:Detail(marauth.language:Get("progression.detail.nexttitle"), marauth.language:Get("progression.detail.highesttitle"), MARAUTH_COLOR_WHITE_60)
    end

    local multiplier, endTime = marauth.progression.skill:GetBooster(character, skill.id)
    if ( multiplier > 1 ) then
        ui.Countdown(detail, marauth.language:Get("progression.booster"), "progression.booster.countdown", endTime, multiplier)
    end

    local bonus = marauth.progression.skill:GetBonus(character, skill.id)
    if ( bonus > 0 ) then
        detail:Detail(marauth.language:Get("progression.detail.bonus"), marauth.language:Get("progression.bonus.value", ui.Number(bonus)), MARAUTH_COLOR_SUCCESS)
    end

    self:AddPractice(detail, character, skill)
end

--- Adds the practice not slept on yet, its cap and how to turn it into experience.
---@realm client
---@param detail Panel
---@param character table
---@param skill table
function VIEW:AddPractice(detail, character, skill)
    if ( !marauth.progression:UsesPractice(skill.id) ) then return end

    local practice = marauth.progression:GetPractice(character, skill.id)
    local cap = marauth.progression:GetPracticeCap(character, skill.id)
    local color = practice >= cap and MARAUTH_COLOR_WARNING or practice > 0 and MARAUTH_COLOR_INFO or MARAUTH_COLOR_WHITE_60
    local value = marauth.language:Get("progression.fraction", ui.Number(practice), ui.Number(cap))

    if ( practice >= cap ) then
        value = marauth.language:Get("progression.practice.full", value)
    end

    detail:Detail(marauth.language:Get("progression.detail.practice"), value, color)
    detail:Body(marauth.language:Get("progression.practice.body"), MARAUTH_COLOR_WHITE_50)
end

--- Adds the practice hints, the half of the picture a new player is missing: what actually raises the skill.
---@realm client
---@param detail Panel
---@param skill table
function VIEW:AddSources(detail, skill)
    local sources = istable(skill.sources) and skill.sources or {}

    detail:Section(marauth.language:Get("progression.section.howto"))

    if ( #sources == 0 ) then
        detail:Body(marauth.language:Get("progression.sources.empty"), MARAUTH_COLOR_WHITE_40)
        return
    end

    for i = 1, #sources do
        detail:Row(marauth.language:Translate(sources[i]))
    end
end

--- Adds the milestone ladder. Reached rungs read solid and tagged, unreached ones are dimmed but still name themselves and their level, and the first unreached one is tagged as next.
---@realm client
---@param detail Panel
---@param character table
---@param skill table
---@param level number
function VIEW:AddMilestones(detail, character, skill, level)
    local milestones = marauth.progression.skill:GetMilestones(skill.id)
    local visible = {}
    local reached = 0

    for i = 1, #milestones do
        if ( milestones[i].bHidden ) then continue end

        visible[#visible + 1] = milestones[i]

        if ( level >= milestones[i].level ) then
            reached = reached + 1
        end
    end

    if ( #visible == 0 ) then return end

    detail:Section(marauth.language:Get("progression.section.milestones"), { trailing = marauth.language:Get("progression.fraction", reached, #visible) })

    local bMarkedNext = false

    for i = 1, #visible do
        local milestone = visible[i]
        local bReached = level >= milestone.level
        local description = isstring(milestone.description) and milestone.description != "" and marauth.language:Translate(milestone.description) or nil

        local row = detail:Row(marauth.language:Translate(milestone.name), description, {
            accent = bReached and MARAUTH_COLOR_WHITE or ui.DIM,
            meta = marauth.language:Get("progression.level.short", math.max(1, milestone.level)),
        })

        if ( bReached ) then
            ui.Tag(row, marauth.language:Get("progression.tag.unlocked"), MARAUTH_COLOR_WHITE_40)
        elseif ( !bMarkedNext ) then
            bMarkedNext = true
            ui.Tag(row, marauth.language:Get("progression.tag.next"), MARAUTH_COLOR_WHITE)
        end
    end
end

ui.views[VIEW.id] = VIEW
