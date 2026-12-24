--- Faction experience: the shared read API for a character's standing inside a faction. Experience accrues per faction rather than per class, so moving between classes inside one faction never costs standing, and moving to a different faction starts that faction at level 1. Writes are server-only and live in `sv_progression.lua`.
---@realm shared

local FACTIONXP = marauth.progression.faction

--- Resolves whatever a caller passed to a faction definition: nil for the character's current faction, a numeric index, a string id, or an already-resolved definition table.
---@realm shared
---@param character CHARACTER|nil
---@param value table|string|number|nil
---@return table|nil faction
function FACTIONXP:Resolve(character, value)
    if ( istable(value) ) then return value end
    if ( isstring(value) ) then return marauth.faction:Get(value) end
    if ( isnumber(value) ) then return marauth.faction:GetByIndex(value) end

    if ( !istable(character) ) then return nil end

    return marauth.faction:GetByIndex(character:GetFaction())
end

--- Whether a faction levels at all. A faction opts out with `FACTION.maxLevel = -1`, which is how the roles that are a state rather than a career (a zombie, an out-of-character body) stay out of every progression view and refuse every award.
---@realm shared
---@param faction table|nil
---@return boolean bHasProgression
function FACTIONXP:HasProgression(faction)
    if ( !istable(faction) ) then return false end

    local maxLevel = tonumber(faction.maxLevel)
    if ( maxLevel and maxLevel < 1 ) then return false end

    return self:GetXPPerLevel(faction) > 0
end

--- The level ceiling for a faction, its own `maxLevel` or the configured default.
---@realm shared
---@param faction table|nil
---@return number maxLevel
function FACTIONXP:GetMaxLevel(faction)
    local fallback = math.max(1, math.floor(tonumber(MARAUTH_CONFIG_FACTION_MAX_LEVEL) or 99))
    if ( !istable(faction) ) then return fallback end

    local maxLevel = tonumber(faction.maxLevel)
    if ( !maxLevel or maxLevel < 1 ) then return fallback end

    return math.floor(maxLevel)
end

--- The per-level experience cost for a faction, its own `xpPerLevel` or the configured default. Zero disables progression as surely as `maxLevel = -1` does, since nothing can ever be earned toward a free level.
---@realm shared
---@param faction table|nil
---@return number xpPerLevel
function FACTIONXP:GetXPPerLevel(faction)
    local fallback = math.max(0, math.floor(tonumber(MARAUTH_CONFIG_FACTION_XP_PER_LEVEL) or 0))
    if ( !istable(faction) ) then return fallback end

    local perLevel = tonumber(faction.xpPerLevel)
    if ( !perLevel ) then return fallback end

    return math.max(0, math.floor(perLevel))
end

--- Reads a character's raw experience in a faction. Unset reads as 0. Stored against the faction's string id, not its index, so adding or removing a faction file never re-points anyone's progress.
---@realm shared
---@param character CHARACTER
---@param value? table|string|number Faction definition, id or index. Defaults to the character's current faction.
---@return number xp
function FACTIONXP:GetXP(character, value)
    local faction = self:Resolve(character, value)
    if ( !istable(faction) or !istable(character) ) then return 0 end

    return math.max(0, tonumber(character:GetStoredSyncVar(MARAUTH_DATA_FACTION_XP_PREFIX .. tostring(faction.id), 0)) or 0)
end

--- Reads a character's level in a faction. A faction without progression always reads level 1.
---@realm shared
---@param character CHARACTER
---@param value? table|string|number Faction definition, id or index. Defaults to the character's current faction.
---@return number level
function FACTIONXP:GetLevel(character, value)
    local faction = self:Resolve(character, value)
    if ( !self:HasProgression(faction) ) then return 1 end

    return marauth.progression:FactionLevelForXP(self:GetXP(character, faction), self:GetXPPerLevel(faction), self:GetMaxLevel(faction))
end

--- The career ladder inside a faction: its classes in display order, each annotated with the gates it declares. This is what turns a faction level from a number into a destination, so a progression view can say "Industrial Supervisor at level 5" rather than only "level 3". The gate fields are read straight off the class definition; whether they are met is the class picker's business, not this function's.
---@realm shared
---@param value table|string|number Faction definition, id or index.
---@return table ladder Array of `{ class, factionLevel, rankPoints, civicPoints, whitelistId }` in `sortOrder`.
function FACTIONXP:GetRankLadder(value)
    local faction = self:Resolve(nil, value)
    if ( !istable(faction) ) then return {} end

    local classes = marauth.class:GetByFaction(faction.index)
    if ( !istable(classes) ) then return {} end

    local ladder = {}
    for i = 1, #classes do
        local class = classes[i]

        ladder[#ladder + 1] = {
            class        = class,
            factionLevel = math.max(0, math.floor(tonumber(class.factionLevel) or 0)),
            rankPoints   = math.max(0, math.floor(tonumber(class.rankPoints) or 0)),
            civicPoints  = math.max(0, math.floor(tonumber(class.civicPoints) or 0)),
            whitelistId  = isstring(class.whitelistId) and class.whitelistId != "" and class.whitelistId or nil,
        }
    end

    return ladder
end

--- The next rung up a faction's ladder for a character: the lowest-level class they have not yet reached the faction level for. Returns nil at the top of the ladder, or for a faction whose classes declare no level gates at all.
---@realm shared
---@param character CHARACTER
---@param value? table|string|number Faction definition, id or index. Defaults to the character's current faction.
---@return table|nil entry The ladder entry, as returned by `GetRankLadder`.
function FACTIONXP:GetNextRank(character, value)
    local faction = self:Resolve(character, value)
    if ( !istable(faction) ) then return nil end

    local level = self:GetLevel(character, faction)
    local ladder = self:GetRankLadder(faction)

    local best = nil
    for i = 1, #ladder do
        local entry = ladder[i]
        if ( entry.factionLevel <= level ) then continue end
        if ( best and best.factionLevel <= entry.factionLevel ) then continue end

        best = entry
    end

    return best
end

--- Breaks a character's standing in a faction into the pieces a bar needs: level, experience earned since reaching it, cost of the next level, and the fraction between them.
---@realm shared
---@param character CHARACTER
---@param value? table|string|number Faction definition, id or index. Defaults to the character's current faction.
---@return number level
---@return number into
---@return number needed
---@return number fraction
function FACTIONXP:GetProgress(character, value)
    local faction = self:Resolve(character, value)
    if ( !self:HasProgression(faction) ) then return 1, 0, 0, 1 end

    local xp = self:GetXP(character, faction)
    local perLevel = self:GetXPPerLevel(faction)
    local maxLevel = self:GetMaxLevel(faction)
    local level = marauth.progression:FactionLevelForXP(xp, perLevel, maxLevel)

    if ( level >= maxLevel ) then return level, 0, 0, 1 end

    local into = xp - marauth.progression:TotalFactionXPForLevel(level, perLevel)
    local needed = marauth.progression:FactionXPForLevel(level + 1, perLevel)
    if ( needed <= 0 ) then return level, into, 0, 1 end

    return level, into, needed, math.Clamp(into / needed, 0, 1)
end
