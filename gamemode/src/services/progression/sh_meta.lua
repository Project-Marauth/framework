--- CHARACTER accessors for progression. Thin wrappers over `marauth.progression` so call sites read `character:GetSkillLevel("scavenging")` rather than threading the service through, matching how the needs and quiz accessors are exposed.
---@realm shared

local CHARACTER = marauth.character.meta

--- Returns the character's raw experience in a skill. Unset reads as 0.
---@realm shared
---@param skillID string
---@return number xp
function CHARACTER:GetSkillXP(skillID)
    return marauth.progression.skill:GetXP(self, skillID)
end

--- Returns the character's level in a skill. Zero experience is level 1.
---@realm shared
---@param skillID string
---@return number level
function CHARACTER:GetSkillLevel(skillID)
    return marauth.progression.skill:GetLevel(self, skillID)
end

--- Returns the character's proficiency title in a skill, one of the `MARAUTH_SKILL_TIERS` names.
---@realm shared
---@param skillID string
---@return string tier
function CHARACTER:GetSkillTier(skillID)
    return marauth.progression.skill:GetTierName(self, skillID)
end

--- Returns the character's standing in a skill broken into level, experience into that level, cost of the next, and the fraction between them.
---@realm shared
---@param skillID string
---@return number level
---@return number into
---@return number needed
---@return number fraction
function CHARACTER:GetSkillProgress(skillID)
    return marauth.progression.skill:GetProgress(self, skillID)
end

--- Returns the character's active experience booster for a skill: the multiplier and the absolute timestamp it lapses at. No booster reads as `1, 0`.
---@realm shared
---@param skillID string
---@return number multiplier
---@return number endTime
function CHARACTER:GetSkillBooster(skillID)
    return marauth.progression.skill:GetBooster(self, skillID)
end

--- Returns the character's raw experience in a faction, defaulting to the one they currently belong to.
---@realm shared
---@param faction? table|string|number Faction definition, id or index.
---@return number xp
function CHARACTER:GetFactionXP(faction)
    return marauth.progression.faction:GetXP(self, faction)
end

--- Returns the character's level in a faction, defaulting to the one they currently belong to. A faction without progression always reads level 1.
---@realm shared
---@param faction? table|string|number Faction definition, id or index.
---@return number level
function CHARACTER:GetFactionLevel(faction)
    return marauth.progression.faction:GetLevel(self, faction)
end

--- Returns the character's balance in a point pool, clamped into the pool's range. Unset reads as 0.
---@realm shared
---@param poolID string
---@return number value
function CHARACTER:GetPoints(poolID)
    return marauth.progression.points:GetValue(self, poolID)
end

--- Returns the character's current tier in a point pool, or nil when the pool has no tiers or the balance sits below the first one. The table returned is the one the schema registered, so extra fields hung on a tier come back with it.
---@realm shared
---@param poolID string
---@return table|nil tier
function CHARACTER:GetPointTier(poolID)
    return marauth.progression.points:GetTier(self, poolID)
end

if ( SERVER ) then
    --- Awards experience in a skill. See `marauth.progression:GiveSkillXP` for the multiplier, persistence and networking behaviour.
    ---@realm server
    ---@param skillID string
    ---@param amount number Raw experience, before multipliers.
    ---@param bIgnoreModifiers? boolean Skip the global rate, the character's booster and the bonus bank. Use for staff grants, where the number typed is the number awarded.
    ---@return boolean success
    ---@return number|string levelOrReason The new level on success, a `MARAUTH_PROGRESSION_FAIL_*` code on failure.
    function CHARACTER:GiveSkillXP(skillID, amount, bIgnoreModifiers)
        return marauth.progression:GiveSkillXP(self, skillID, amount, bIgnoreModifiers)
    end

    --- Sets a character's raw experience in a skill outright.
    ---@realm server
    ---@param skillID string
    ---@param xp number
    ---@return boolean success
    ---@return number|string levelOrReason
    function CHARACTER:SetSkillXP(skillID, xp)
        return marauth.progression:SetSkillXP(self, skillID, xp)
    end

    --- Sets a character's level in a skill, resolving the experience it takes to sit exactly at the start of that level.
    ---@realm server
    ---@param skillID string
    ---@param level number
    ---@return boolean success
    ---@return number|string levelOrReason
    function CHARACTER:SetSkillLevel(skillID, level)
        return marauth.progression:SetSkillLevel(self, skillID, level)
    end

    --- Awards faction experience, defaulting to the faction the character currently belongs to.
    ---@realm server
    ---@param amount number
    ---@param faction? table|string|number Faction definition, id or index.
    ---@param bIgnoreModifiers? boolean Skip the global rate.
    ---@return boolean success
    ---@return number|string levelOrReason
    function CHARACTER:GiveFactionXP(amount, faction, bIgnoreModifiers)
        return marauth.progression:GiveFactionXP(self, amount, faction, bIgnoreModifiers)
    end

    --- Sets a character's raw faction experience outright.
    ---@realm server
    ---@param xp number
    ---@param faction? table|string|number Faction definition, id or index.
    ---@return boolean success
    ---@return number|string levelOrReason
    function CHARACTER:SetFactionXP(xp, faction)
        return marauth.progression:SetFactionXP(self, xp, faction)
    end

    --- Adds to a character's balance in a point pool. Negative amounts are rejected; use `TakePoints`.
    ---@realm server
    ---@param poolID string
    ---@param amount number
    ---@return boolean success
    ---@return number|string valueOrReason
    function CHARACTER:GivePoints(poolID, amount)
        return marauth.progression:GivePoints(self, poolID, amount)
    end

    --- Subtracts from a character's balance in a point pool, refusing when the balance would go negative.
    ---@realm server
    ---@param poolID string
    ---@param amount number
    ---@return boolean success
    ---@return number|string valueOrReason
    function CHARACTER:TakePoints(poolID, amount)
        return marauth.progression:TakePoints(self, poolID, amount)
    end

    --- Sets a character's balance in a point pool outright.
    ---@realm server
    ---@param poolID string
    ---@param value number
    ---@return boolean success
    ---@return number|string valueOrReason
    function CHARACTER:SetPoints(poolID, value)
        return marauth.progression:SetPoints(self, poolID, value)
    end
end
