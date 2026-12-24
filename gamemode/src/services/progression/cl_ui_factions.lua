--- The Factions view of the Progression tab: every faction that levels, the character's own first, and a detail with the faction level, the bar toward the next and the career ladder. The ladder's requirement marks come from the class picker's own registry rather than a second copy of the rules, so this view and the join NPC can never disagree about whether someone qualifies.
---@realm client

local ui = marauth.progression.ui

local VIEW = {
    id = "factions",
    title = "@progression.factions.title",
    order = 30,
    emptyTitle = "@progression.factions.empty.title",
    emptyBody = "@progression.factions.empty.body",
    pickTitle = "@progression.factions.pick.title",
    pickBody = "@progression.factions.pick.body",
}

--- Whether any registered faction levels.
---@realm client
---@return boolean
function VIEW:IsAvailable()
    local factions = marauth.faction:GetAll()

    for i = 1, #factions do
        if ( marauth.progression.faction:HasProgression(factions[i]) ) then return true end
    end

    return false
end

--- The factions that level, in display order. A faction that opted out of progression is absent rather than shown at a permanent level 1.
---@realm client
---@return table factions
function VIEW:GetOrderedFactions()
    local results = {}
    local factions = marauth.faction:GetAll()

    for i = 1, #factions do
        if ( marauth.progression.faction:HasProgression(factions[i]) ) then
            results[#results + 1] = factions[i]
        end
    end

    table.sort(results, function(a, b)
        local orderA = tonumber(a.sortOrder) or 50
        local orderB = tonumber(b.sortOrder) or 50
        if ( orderA == orderB ) then return a.index < b.index end

        return orderA < orderB
    end)

    return results
end

--- The next rank and the level it opens at, or that the top has been reached. `bPrefixed` puts "Next: " in front of it.
---@realm client
---@param character table
---@param faction table
---@param bPrefixed? boolean
---@return string
function VIEW:GetNextRankText(character, faction, bPrefixed)
    local nextRank = marauth.progression.faction:GetNextRank(character, faction)
    if ( !istable(nextRank) ) then return marauth.language:Get("progression.rank.highest") end

    local text = marauth.language:Get("progression.rank.next", marauth.language:Translate(nextRank.class.name or nextRank.class.id), nextRank.factionLevel)
    if ( !bPrefixed ) then return text end

    return marauth.language:Get("progression.next", text)
end

--- The character's own faction in its own section, then every other faction that levels.
---@realm client
---@param character table
---@return table groups
function VIEW:GetGroups(character)
    local current, others = {}, {}
    local factions = self:GetOrderedFactions()
    local currentIndex = character:GetFaction()

    for i = 1, #factions do
        local faction = factions[i]
        local level, _, _, fraction = marauth.progression.faction:GetProgress(character, faction)
        local bCurrent = faction.index == currentIndex

        local entry = {
            id = faction.id,
            primary = marauth.language:Translate(faction.name or faction.id),
            secondary = self:GetNextRankText(character, faction, true),
            meta = marauth.language:Get("progression.level.short", level),
            fraction = fraction,
            lineColor = faction.color,
            icon = marauth.faction:GetIconMaterial(faction),
        }

        if ( bCurrent ) then
            current[#current + 1] = entry
        else
            others[#others + 1] = entry
        end
    end

    return {
        { title = marauth.language:Get("progression.faction.yours"), entries = current },
        { title = marauth.language:Get("progression.faction.others"), trailing = tostring(#others), entries = others },
    }
end

--- Opens on the character's own faction.
---@realm client
---@param character table
---@return string|nil factionID
function VIEW:GetDefault(character)
    local faction = marauth.faction:GetByIndex(character:GetFaction())

    return istable(faction) and faction.id or nil
end

--- Builds the requirement marks for one rung. Prefers the class picker's registered requirements, the same shared `evaluate` functions the join NPC draws and the server enforces; falls back to the gate fields on the class when the class-picker addon is absent, so a schema running without it still gets a readable ladder.
---@realm client
---@param character table
---@param faction table
---@param entry table A `GetRankLadder` entry.
---@return table requirements Array of `{ text, bMet }`.
function VIEW:BuildRequirements(character, faction, entry)
    local requirements = {}
    local class = entry.class

    local picker = istable(marauth.npc) and marauth.npc.classPicker or nil
    if ( istable(picker) and isfunction(picker.GetRequirements) ) then
        local definitions = picker:GetRequirements(faction, class)

        for i = 1, #definitions do
            local definition = definitions[i]

            local bOk, current, max, bPassed = pcall(definition.evaluate, marauth.client, character, class)
            if ( !bOk or current == nil ) then continue end

            local label = marauth.language:Translate(definition.label)
            local text = label
            if ( isnumber(current) and isnumber(max) ) then
                text = marauth.language:Get("progression.requirement.count", label, current, max)
            elseif ( isstring(current) ) then
                text = marauth.language:Get("progression.requirement.text", label, current)
            end

            requirements[#requirements + 1] = { text = text, bMet = bPassed != false }
        end

        return requirements
    end

    if ( entry.factionLevel > 0 ) then
        local level = marauth.progression.faction:GetLevel(character, faction)
        requirements[#requirements + 1] = { text = marauth.language:Get("progression.requirement.level", level, entry.factionLevel), bMet = level >= entry.factionLevel }
    end

    if ( entry.rankPoints > 0 ) then
        local points = character:GetPoints("rankpoints")
        requirements[#requirements + 1] = { text = marauth.language:Get("progression.requirement.rankpoints", ui.Number(points), ui.Number(entry.rankPoints)), bMet = points >= entry.rankPoints }
    end

    if ( entry.whitelistId ) then
        requirements[#requirements + 1] = { text = marauth.language:Get("progression.requirement.whitelist"), bMet = marauth.whitelist:Has(character, entry.whitelistId, "class") }
    end

    return requirements
end

--- Builds a faction's detail: heading with the level, the bar to the next level, standing lines and the career ladder.
---@realm client
---@param detail Panel
---@param character table
---@param factionID string
function VIEW:BuildDetail(detail, character, factionID)
    local faction = marauth.faction:Get(factionID)
    if ( !istable(faction) ) then
        detail:Empty(marauth.language:Get("progression.faction.unavailable.title"), marauth.language:Get("progression.faction.unavailable.body"))
        return
    end

    local level, into, needed, fraction = marauth.progression.faction:GetProgress(character, faction)
    local bCurrent = faction.index == character:GetFaction()
    local class = bCurrent and marauth.class:GetByIndex(character:GetClass()) or nil
    local eyebrow = istable(class) and marauth.language:Translate(class.name) or ( bCurrent and marauth.language:Get("progression.faction.yours") or nil )

    ui.Heading(detail, marauth.language:Translate(faction.name or faction.id), eyebrow, level, marauth.language:Get("progression.level.caption"), faction.color)

    if ( isstring(faction.description) and faction.description != "" ) then
        detail:Body(marauth.language:Translate(faction.description))
    end

    if ( needed > 0 ) then
        ui.Rail(detail, "factions.rail." .. faction.id, fraction, marauth.language:Get("progression.rail.next", level + 1), marauth.language:Get("progression.fraction", ui.Number(into), ui.Number(needed)), faction.color)
    else
        ui.Rail(detail, "factions.rail." .. faction.id, 1, marauth.language:Get("progression.rail.mastered"), marauth.language:Get("progression.level", level), faction.color)
    end

    detail:Section(marauth.language:Get("progression.section.standing"))
    detail:Detail(marauth.language:Get("progression.detail.experience"), ui.Number(marauth.progression.faction:GetXP(character, faction)))
    detail:Detail(marauth.language:Get("progression.detail.nextrank"), self:GetNextRankText(character, faction), MARAUTH_COLOR_WHITE_60)

    self:AddCareer(detail, character, faction)
end

--- Adds the career ladder: one rung per class in order, its requirements marked, the held rank and the ones open to the character tagged, and the first one still out of reach tagged as next.
---@realm client
---@param detail Panel
---@param character table
---@param faction table
function VIEW:AddCareer(detail, character, faction)
    local ladder = marauth.progression.faction:GetRankLadder(faction)

    detail:Section(marauth.language:Get("progression.section.career"), { trailing = #ladder > 0 and marauth.language:Get("progression.ranks", #ladder) or nil })

    if ( #ladder == 0 ) then
        detail:Body(marauth.language:Get("progression.career.empty"), MARAUTH_COLOR_WHITE_40)
        return
    end

    local currentClass = faction.index == character:GetFaction() and character:GetClass() or nil
    local bMarkedNext = false

    for i = 1, #ladder do
        local entry = ladder[i]
        local requirements = self:BuildRequirements(character, faction, entry)
        local bHeld = currentClass != nil and currentClass == entry.class.index

        local bOpen = true
        for j = 1, #requirements do
            if ( !requirements[j].bMet ) then
                bOpen = false
                break
            end
        end

        local rung = ui.Rung(detail, marauth.language:Translate(entry.class.name or entry.class.id), requirements, ( bOpen or bHeld ) and MARAUTH_COLOR_WHITE or ui.DIM)
        rung:SetMeta(string.format("%02d", i))

        if ( bHeld ) then
            ui.Tag(rung, marauth.language:Get("progression.tag.held"), MARAUTH_COLOR_WHITE)
        elseif ( bOpen ) then
            ui.Tag(rung, marauth.language:Get("progression.tag.open"), MARAUTH_COLOR_SUCCESS)
        elseif ( !bMarkedNext ) then
            bMarkedNext = true
            ui.Tag(rung, marauth.language:Get("progression.tag.next"), MARAUTH_COLOR_WHITE_60)
        end
    end

    detail:Body(marauth.language:Get("progression.career.note"), MARAUTH_COLOR_WHITE_40, "marauth.kit.small"):DockMargin(0, ScreenScale(4), 0, 0)
end

ui.views[VIEW.id] = VIEW
