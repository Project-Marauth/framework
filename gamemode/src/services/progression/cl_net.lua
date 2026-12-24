--- Receives progression values for the local character. Progression is private, so the server only ever sends these to their owner. Each section of the payload carries whichever values actually moved, and the same hooks the server ran are re-fired here so a consumer watches one hook on both realms.
---@realm client

-- Payload section -> the `character.data` key prefix it patches. Values are written verbatim; the boost section holds a table rather than a number, which is why the write is generic rather than a `tonumber`.
local SECTIONS = {
    { key = "skills",   prefix = MARAUTH_DATA_SKILL_PREFIX },
    { key = "boosts",   prefix = MARAUTH_DATA_SKILL_BOOST_PREFIX },
    { key = "bonuses",  prefix = MARAUTH_DATA_SKILL_BONUS_PREFIX },
    { key = "practice", prefix = MARAUTH_DATA_SKILL_PRACTICE_PREFIX },
    { key = "data",     prefix = "" },
    { key = "faction",  prefix = MARAUTH_DATA_FACTION_XP_PREFIX },
    { key = "points",   prefix = MARAUTH_DATA_POINTS_PREFIX },
}

-- Reads the state a value is about to replace: the raw amount, so a listener can work out what was earned, and the level or tier, so it can tell a level-up from ordinary progress. Neither is sent by the server, because the client already holds the value it is being asked to overwrite.
local function captureBefore(character, payload)
    local before = { skills = {}, skillXP = {}, practice = {}, faction = {}, factionXP = {}, points = {}, pointValue = {} }
    if ( payload.bFull ) then return before end

    if ( istable(payload.practice) ) then
        for id in pairs(payload.practice) do
            before.practice[id] = marauth.progression:GetPractice(character, id)
        end
    end

    if ( istable(payload.skills) ) then
        for id in pairs(payload.skills) do
            before.skills[id] = marauth.progression.skill:GetLevel(character, id)
            before.skillXP[id] = marauth.progression.skill:GetXP(character, id)
        end
    end

    if ( istable(payload.faction) ) then
        for id in pairs(payload.faction) do
            local faction = marauth.faction:Get(id)
            if ( !istable(faction) ) then continue end

            before.faction[id] = marauth.progression.faction:GetLevel(character, faction)
            before.factionXP[id] = marauth.progression.faction:GetXP(character, faction)
        end
    end

    if ( istable(payload.points) ) then
        for id in pairs(payload.points) do
            before.points[id] = marauth.progression.points:GetTier(character, id)
            before.pointValue[id] = marauth.progression.points:GetValue(character, id)
        end
    end

    return before
end

-- Every hook here is fired with the same argument list the server fired it with, previous value included, so a listener can be written once and work on both realms.
local function runChangeHooks(character, payload, before)
    if ( payload.bFull ) then return end

    if ( istable(payload.practice) ) then
        for id, value in pairs(payload.practice) do
            hook.Run("OnSkillPracticeChanged", character, id, value, before.practice[id] or 0)
        end
    end

    if ( istable(payload.skills) ) then
        for id, xp in pairs(payload.skills) do
            hook.Run("OnSkillXPChanged", character, id, xp, before.skillXP[id] or 0)

            local level = marauth.progression.skill:GetLevel(character, id)
            local previous = before.skills[id] or 1
            if ( level == previous ) then continue end

            hook.Run("OnSkillLevelUp", character, id, level, previous)

            for step = math.min(level, previous) + 1, math.max(level, previous) do
                local milestones = marauth.progression.skill:GetMilestonesAt(id, step)
                for i = 1, #milestones do
                    hook.Run("OnSkillMilestoneReached", character, id, milestones[i])
                end
            end
        end
    end

    if ( istable(payload.faction) ) then
        for id, xp in pairs(payload.faction) do
            local faction = marauth.faction:Get(id)
            if ( !istable(faction) ) then continue end

            hook.Run("OnFactionXPChanged", character, faction, xp, before.factionXP[id] or 0)

            local level = marauth.progression.faction:GetLevel(character, faction)
            local previous = before.faction[id] or 1
            if ( level != previous ) then
                hook.Run("OnFactionLevelUp", character, faction, level, previous)
            end
        end
    end

    if ( istable(payload.points) ) then
        for id, value in pairs(payload.points) do
            hook.Run("OnPointsChanged", character, id, value, before.pointValue[id] or 0)

            local tier = marauth.progression.points:GetTier(character, id)
            if ( tier != before.points[id] ) then
                hook.Run("OnPointTierChanged", character, id, tier, before.points[id])
            end
        end
    end
end

net.Receive("marauth.progression.set", function()
    local payload = net.ReadTable()
    if ( !istable(payload) ) then return end

    local client = LocalPlayer()
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    character.data = character.data or {}

    local before = captureBefore(character, payload)

    for i = 1, #SECTIONS do
        local section = SECTIONS[i]
        local values = payload[section.key]
        if ( !istable(values) ) then continue end

        for id, value in pairs(values) do
            character.data[section.prefix .. id] = value
        end
    end

    runChangeHooks(character, payload, before)
end)
