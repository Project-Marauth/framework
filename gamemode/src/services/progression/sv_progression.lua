--- Server-side progression: the mutators, the persistence policy and the owner-only replication. Read-only access is realm-agnostic and lives in the `sh_` files.
---@realm server

-- Set on `character.tempData` whenever a write lands that was not important enough to pay a database write for on the spot. The disconnect flush consults it so a player who earned experience without crossing a level still keeps it, while a player who earned nothing does not cost a redundant save.
local DIRTY_KEY = "progression.dirty"

-- Written directly rather than through `CHARACTER:SetStoredSyncVar`, which finishes by calling `CHARACTER:Sync` and therefore broadcasts the entire character projection to every player on the server. That is the correct cost for a faction change and an absurd one for an experience tick, so progression owns its persistence (`character.data`, picked up by the normal character save) and its replication (`progression.set`, owner only) separately, exactly as `marauth.needs` does.
local function writeStored(character, key, value)
    character.data = character.data or {}
    character.data[key] = value
end

local function markDirty(character)
    character.tempData = character.tempData or {}
    character.tempData[DIRTY_KEY] = true
end

--- Scales an award by a rate and returns a whole number. The fraction left over is paid as a chance at one more point instead of being dropped, so a rate of 1.5 is worth 1.5 on average even to an award of 1, which plain flooring would leave untouched.
---@param amount number
---@param multiplier number
---@return number scaled
local function scaleAward(amount, multiplier)
    local scaled = amount * multiplier
    local whole = math.floor(scaled)
    if ( math.random() < scaled - whole ) then return whole + 1 end

    return whole
end

--- Marks a character as holding progress the disconnect flush must save.
---@realm server
---@param character CHARACTER
function marauth.progression:MarkDirty(character)
    if ( istable(character) ) then markDirty(character) end
end

--- Persists the character now and clears the dirty flag. Called on the transitions worth paying a database write for: a level gained, a tier crossed, a grant handed out by staff.
---@realm server
---@param character CHARACTER
function marauth.progression:Flush(character)
    if ( !istable(character) ) then return end

    character.tempData = character.tempData or {}
    character.tempData[DIRTY_KEY] = nil

    if ( marauth.character and isfunction(marauth.character.Save) ) then
        marauth.character:Save(character)
    end
end

--- Sends a progression payload to the character's owning player. Progression is private, so this is always a targeted send and never a broadcast. The payload carries only what changed: `{ skills = { id = xp }, boosts = { id = { multiplier, endTime } }, bonuses = { id = amount }, practice = { id = amount }, data = { key = value }, faction = { factionID = xp }, points = { poolID = value } }`.
---@realm server
---@param character CHARACTER
---@param payload table
function marauth.progression:Push(character, payload)
    if ( !istable(character) or !istable(payload) ) then return end

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    net.Start("marauth.progression.set")
        net.WriteTable(payload)
    net.Send(client)
end

--- Pushes every tracked value to the owner in one message. Used on character load, where the client has no prior state to patch.
---@realm server
---@param character CHARACTER
function marauth.progression:Sync(character)
    if ( !istable(character) ) then return end

    local payload = { bFull = true, skills = {}, boosts = {}, bonuses = {}, practice = {}, faction = {}, points = {}, data = {} }

    for key, value in pairs(character.data or {}) do
        if ( isstring(key) and (string.StartsWith(key, MARAUTH_DATA_CRAFT_REPEAT_PREFIX) or string.StartsWith(key, MARAUTH_DATA_CRAFT_KNOWN_PREFIX)) ) then
            payload.data[key] = value
        end
    end

    local skills = self.skill:GetAll()
    for i = 1, #skills do
        local id = skills[i].id
        payload.skills[id] = self.skill:GetXP(character, id)
        payload.bonuses[id] = self.skill:GetBonus(character, id)
        payload.practice[id] = self:GetPractice(character, id)

        local stored = character:GetStoredSyncVar(MARAUTH_DATA_SKILL_BOOST_PREFIX .. id, nil)
        if ( istable(stored) ) then payload.boosts[id] = stored end
    end

    local pools = self.points:GetAll()
    for i = 1, #pools do
        payload.points[pools[i].id] = self.points:GetValue(character, pools[i].id)
    end

    local factions = marauth.faction:GetAll()
    for i = 1, #factions do
        local faction = factions[i]
        if ( !self.faction:HasProgression(faction) ) then continue end

        payload.faction[tostring(faction.id)] = self.faction:GetXP(character, faction)
    end

    self:Push(character, payload)
end

-- ---------------------------------------------------------------------------
-- Skills
-- ---------------------------------------------------------------------------

--- Sets a character's raw experience in a skill, clamped to the skill's ceiling. Everything else that writes skill experience funnels through here, so the level-change hook, the milestone hook and the save policy all live in one place.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param xp number
---@return boolean success
---@return number|string levelOrReason
function marauth.progression:SetSkillXP(character, skillID, xp)
    local inventory = istable(character) and character.inventory or nil
    if ( inventory and inventory.bAtomicExchange ) then
        inventory.exchangeProgressionCallbacks = inventory.exchangeProgressionCallbacks or {}
        inventory.exchangeProgressionCallbacks[#inventory.exchangeProgressionCallbacks + 1] = function() marauth.progression:SetSkillXP(character, skillID, xp) end
        return true, self.skill:GetLevel(character, skillID)
    end

    local skill = self.skill:Get(skillID)
    if ( !skill or !istable(character) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_SKILL end

    local maxLevel = self.skill:GetMaxLevel(skillID)
    local ceiling = self:TotalXPForLevel(maxLevel)

    xp = math.Clamp(math.floor(tonumber(xp) or 0), 0, ceiling)

    local previous = self.skill:GetXP(character, skillID)
    local previousLevel = self.skill:GetLevel(character, skillID)
    if ( xp == previous ) then return true, previousLevel end

    writeStored(character, MARAUTH_DATA_SKILL_PREFIX .. skillID, xp)
    self:Push(character, { skills = { [skillID] = xp } })

    hook.Run("OnSkillXPChanged", character, skillID, xp, previous)

    local level = self.skill:GetLevel(character, skillID)
    if ( level == previousLevel ) then
        markDirty(character)
        return true, level
    end

    hook.Run("OnSkillLevelUp", character, skillID, level, previousLevel)

    for step = math.min(level, previousLevel) + 1, math.max(level, previousLevel) do
        local milestones = self.skill:GetMilestonesAt(skillID, step)
        for i = 1, #milestones do
            hook.Run("OnSkillMilestoneReached", character, skillID, milestones[i])
        end
    end

    self:Flush(character)

    return true, level
end

--- Sets a character's level in a skill, resolving the experience needed to sit exactly at the start of that level. Levelling down discards the progress into the level being left, which is the intent when staff correct a level rather than an experience total.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param level number
---@return boolean success
---@return number|string levelOrReason
function marauth.progression:SetSkillLevel(character, skillID, level)
    if ( !self.skill:Get(skillID) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_SKILL end

    level = math.Clamp(math.floor(tonumber(level) or 1), 1, self.skill:GetMaxLevel(skillID))

    return self:SetSkillXP(character, skillID, self:TotalXPForLevel(level))
end

--- Resolves the multiplier an award into `skillID` is scaled by: the global rate, then the character's active booster, then whatever the `GetSkillXPMultiplier` hook returns. Schemas layer premium status or an event bonus there rather than editing this service.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param amount number The pre-multiplier amount, passed to the hook for context.
---@return number multiplier
function marauth.progression:GetXPMultiplier(character, skillID, amount)
    local multiplier = self.skill:GetRate(character, skillID)
    local override = hook.Run("GetSkillXPMultiplier", character:GetPlayer(), skillID, amount, multiplier)
    if ( isnumber(override) ) then return math.max(0, override) end

    return multiplier
end

--- Awards experience in a skill. The amount is scaled by the global rate and the character's booster, then any banked bonus experience is added on top and consumed. When the skill uses practice the result banks as practice instead (see `sv_practice.lua`). A skill nobody registered is refused rather than silently created: a typo in an item's `craftingSkill` should surface, not quietly accumulate against a skill no card will ever show.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param amount number Raw experience, before multipliers.
---@param bIgnoreModifiers? boolean Skip the rate, the booster and the bonus bank. Staff grants use this so the number typed is the number awarded.
---@return boolean success
---@return number|string levelOrReason
function marauth.progression:GiveSkillXP(character, skillID, amount, bIgnoreModifiers)
    local inventory = istable(character) and character.inventory or nil
    if ( inventory and inventory.bAtomicExchange ) then
        inventory.exchangeProgressionCallbacks = inventory.exchangeProgressionCallbacks or {}
        inventory.exchangeProgressionCallbacks[#inventory.exchangeProgressionCallbacks + 1] = function() marauth.progression:GiveSkillXP(character, skillID, amount, bIgnoreModifiers) end
        return true, self.skill:GetLevel(character, skillID)
    end

    if ( !self.skill:Get(skillID) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_SKILL end
    if ( !istable(character) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_SKILL end

    amount = math.floor(tonumber(amount) or 0)
    if ( amount == 0 ) then return false, MARAUTH_PROGRESSION_FAIL_BAD_AMOUNT end

    if ( !bIgnoreModifiers and amount > 0 ) then
        amount = scaleAward(amount, self:GetXPMultiplier(character, skillID, amount))

        local bonus = self.skill:GetBonus(character, skillID)
        if ( bonus > 0 ) then
            amount = amount + bonus
            self:SetBonus(character, skillID, 0)
        end

        if ( self:UsesPractice(skillID) ) then
            self:AddPractice(character, skillID, amount)
            return true, self.skill:GetLevel(character, skillID)
        end
    end

    return self:SetSkillXP(character, skillID, self.skill:GetXP(character, skillID) + amount)
end

--- Applies a temporary experience multiplier to a skill. Re-applying the same multiplier extends the existing deadline rather than replacing it; a different one only takes over when it is an improvement or the current booster has already lapsed, so handing out a small booster can never downgrade a player mid-event.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param multiplier number Must be greater than 1 to mean anything.
---@param duration number Seconds from now.
---@return boolean success
function marauth.progression:ApplyBooster(character, skillID, multiplier, duration)
    if ( !self.skill:Get(skillID) or !istable(character) ) then return false end

    multiplier = math.max(1, tonumber(multiplier) or 1)
    duration = math.max(0, math.floor(tonumber(duration) or 0))
    if ( multiplier <= 1 or duration <= 0 ) then return false end

    local currentMultiplier, currentEnd = self.skill:GetBooster(character, skillID)
    local endTime = os.time() + duration

    if ( currentEnd > os.time() ) then
        if ( multiplier == currentMultiplier ) then
            endTime = currentEnd + duration
        elseif ( multiplier < currentMultiplier ) then
            return false
        end
    end

    local entry = { multiplier = multiplier, endTime = endTime }

    writeStored(character, MARAUTH_DATA_SKILL_BOOST_PREFIX .. skillID, entry)
    self:Push(character, { boosts = { [skillID] = entry } })

    hook.Run("OnSkillBoosterChanged", character, skillID, multiplier, endTime)
    self:Flush(character)

    return true
end

--- Clears any experience booster on a skill, writing a lapsed entry rather than dropping the key so the owner is told the booster is gone instead of quietly keeping the one they last saw. `ApplyBooster` refuses to lower a live multiplier, so this is the only way back down from one handed out by mistake.
---@realm server
---@param character CHARACTER
---@param skillID string
---@return boolean success False when the skill is unregistered or no booster was active in the first place.
function marauth.progression:ClearBooster(character, skillID)
    if ( !self.skill:Get(skillID) or !istable(character) ) then return false end

    local multiplier = self.skill:GetBooster(character, skillID)
    if ( multiplier <= 1 ) then return false end

    local entry = { multiplier = 1, endTime = 0 }

    writeStored(character, MARAUTH_DATA_SKILL_BOOST_PREFIX .. skillID, entry)
    self:Push(character, { boosts = { [skillID] = entry } })

    hook.Run("OnSkillBoosterChanged", character, skillID, 1, 0)
    self:Flush(character)

    return true
end

--- Sets the flat bonus experience banked against a skill, consumed whole by the next award into it.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param amount number
---@return boolean success
function marauth.progression:SetBonus(character, skillID, amount)
    local inventory = istable(character) and character.inventory or nil
    if ( inventory and inventory.bAtomicExchange ) then
        inventory.exchangeProgressionCallbacks = inventory.exchangeProgressionCallbacks or {}
        inventory.exchangeProgressionCallbacks[#inventory.exchangeProgressionCallbacks + 1] = function() marauth.progression:SetBonus(character, skillID, amount) end
        return true
    end

    if ( !self.skill:Get(skillID) or !istable(character) ) then return false end

    amount = math.max(0, math.floor(tonumber(amount) or 0))

    writeStored(character, MARAUTH_DATA_SKILL_BONUS_PREFIX .. skillID, amount)
    self:Push(character, { bonuses = { [skillID] = amount } })

    hook.Run("OnSkillBonusChanged", character, skillID, amount)
    markDirty(character)

    return true
end

--- Adds to the flat bonus experience banked against a skill.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param amount number
---@return boolean success
function marauth.progression:GiveBonus(character, skillID, amount)
    local inventory = istable(character) and character.inventory or nil
    if ( inventory and inventory.bAtomicExchange ) then
        inventory.exchangeProgressionCallbacks = inventory.exchangeProgressionCallbacks or {}
        inventory.exchangeProgressionCallbacks[#inventory.exchangeProgressionCallbacks + 1] = function() marauth.progression:GiveBonus(character, skillID, amount) end
        return true
    end

    return self:SetBonus(character, skillID, self.skill:GetBonus(character, skillID) + (tonumber(amount) or 0))
end

-- ---------------------------------------------------------------------------
-- Faction experience
-- ---------------------------------------------------------------------------

--- Sets a character's raw experience in a faction, clamped to that faction's ceiling. Refuses for a faction with no progression.
---@realm server
---@param character CHARACTER
---@param xp number
---@param value? table|string|number Faction definition, id or index. Defaults to the character's current faction.
---@return boolean success
---@return number|string levelOrReason
function marauth.progression:SetFactionXP(character, xp, value)
    if ( !istable(character) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_FACTION end

    local faction = self.faction:Resolve(character, value)
    if ( !istable(faction) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_FACTION end
    if ( !self.faction:HasProgression(faction) ) then return false, MARAUTH_PROGRESSION_FAIL_NO_PROGRESSION end

    local perLevel = self.faction:GetXPPerLevel(faction)
    local ceiling = self:TotalFactionXPForLevel(self.faction:GetMaxLevel(faction), perLevel)

    xp = math.Clamp(math.floor(tonumber(xp) or 0), 0, ceiling)

    local previous = self.faction:GetXP(character, faction)
    local previousLevel = self.faction:GetLevel(character, faction)
    if ( xp == previous ) then return true, previousLevel end

    writeStored(character, MARAUTH_DATA_FACTION_XP_PREFIX .. tostring(faction.id), xp)
    self:Push(character, { faction = { [tostring(faction.id)] = xp } })

    hook.Run("OnFactionXPChanged", character, faction, xp, previous)

    local level = self.faction:GetLevel(character, faction)
    if ( level == previousLevel ) then
        markDirty(character)
        return true, level
    end

    hook.Run("OnFactionLevelUp", character, faction, level, previousLevel)
    self:Flush(character)

    return true, level
end

--- Awards faction experience, scaled by the global rate unless told otherwise. Defaults to the faction the character currently belongs to, which is what a salary tick or an on-duty reward wants.
---@realm server
---@param character CHARACTER
---@param amount number
---@param value? table|string|number Faction definition, id or index.
---@param bIgnoreModifiers? boolean
---@return boolean success
---@return number|string levelOrReason
function marauth.progression:GiveFactionXP(character, amount, value, bIgnoreModifiers)
    if ( !istable(character) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_FACTION end

    local faction = self.faction:Resolve(character, value)
    if ( !istable(faction) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_FACTION end

    amount = math.floor(tonumber(amount) or 0)
    if ( amount == 0 ) then return false, MARAUTH_PROGRESSION_FAIL_BAD_AMOUNT end

    if ( !bIgnoreModifiers and amount > 0 ) then
        amount = scaleAward(amount, math.max(0, tonumber(MARAUTH_CONFIG_XP_MULTIPLIER) or 1))
    end

    return self:SetFactionXP(character, self.faction:GetXP(character, faction) + amount, faction)
end

-- ---------------------------------------------------------------------------
-- Point pools
-- ---------------------------------------------------------------------------

--- Sets a character's balance in a point pool, clamped into the pool's range. Everything that writes a pool funnels through here so the tier hook and the save policy stay in one place.
---@realm server
---@param character CHARACTER
---@param poolID string
---@param value number
---@return boolean success
---@return number|string valueOrReason
function marauth.progression:SetPoints(character, poolID, value)
    local pool = self.points:Get(poolID)
    if ( !pool or !istable(character) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_POOL end

    value = math.max(0, math.floor(tonumber(value) or 0))
    if ( pool.max > 0 ) then value = math.min(value, pool.max) end

    local previous = self.points:GetValue(character, poolID)
    if ( value == previous ) then return true, previous end

    local previousTier = self.points:GetTierFor(poolID, previous)

    writeStored(character, MARAUTH_DATA_POINTS_PREFIX .. poolID, value)
    self:Push(character, { points = { [poolID] = value } })

    hook.Run("OnPointsChanged", character, poolID, value, previous)

    local tier = self.points:GetTierFor(poolID, value)
    if ( tier == previousTier ) then
        markDirty(character)
        return true, value
    end

    hook.Run("OnPointTierChanged", character, poolID, tier, previousTier)
    self:Flush(character)

    return true, value
end

--- Adds to a character's balance in a point pool. Negative amounts are refused so a caller cannot quietly drain a pool through the wrong entry point.
---@realm server
---@param character CHARACTER
---@param poolID string
---@param amount number
---@return boolean success
---@return number|string valueOrReason
function marauth.progression:GivePoints(character, poolID, amount)
    if ( !self.points:Get(poolID) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_POOL end

    amount = math.floor(tonumber(amount) or 0)
    if ( amount <= 0 ) then return false, MARAUTH_PROGRESSION_FAIL_BAD_AMOUNT end

    return self:SetPoints(character, poolID, self.points:GetValue(character, poolID) + amount)
end

--- Subtracts from a character's balance in a point pool, refusing outright when the balance cannot cover it rather than clamping to zero: spending points the character does not have should fail, not partially succeed.
---@realm server
---@param character CHARACTER
---@param poolID string
---@param amount number
---@return boolean success
---@return number|string valueOrReason
function marauth.progression:TakePoints(character, poolID, amount)
    if ( !self.points:Get(poolID) ) then return false, MARAUTH_PROGRESSION_FAIL_INVALID_POOL end

    amount = math.floor(tonumber(amount) or 0)
    if ( amount <= 0 ) then return false, MARAUTH_PROGRESSION_FAIL_BAD_AMOUNT end

    local value = self.points:GetValue(character, poolID)
    if ( value < amount ) then return false, MARAUTH_PROGRESSION_FAIL_NOT_ENOUGH end

    return self:SetPoints(character, poolID, value - amount)
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

--- Pushes a character's full progression state to its owner. Nothing is seeded: an unset skill, faction or pool already reads as zero everywhere, so a character predating a newly registered track needs no migration.
---@realm server
---@param character CHARACTER
function marauth.progression:Initialize(character)
    if ( !istable(character) ) then return end

    character.data = character.data or {}
    character.tempData = character.tempData or {}

    self:Sync(character)
    self:ConsolidateOffline(character)
end

hook.Add("OnCharacterCreated", "marauth.progression.initialize", function(client, character)
    marauth.progression:Initialize(character)
end)

hook.Add("OnCharacterInventoryLoaded", "marauth.progression.initialize", function(client, character)
    marauth.progression:Initialize(character)
end)

-- Levels and tiers save on the spot, but the drift between them would otherwise be handed back to whatever was last persisted. The dirty flag keeps this to the players who actually earned something this session.
hook.Add("PlayerDisconnected", "marauth.progression.save", function(client)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) or !istable(character.tempData) ) then return end
    if ( !character.tempData[DIRTY_KEY] ) then return end

    marauth.progression:Flush(character)
end)
