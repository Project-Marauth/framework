--- Practice and sleep, the server side. Awards bank as practice (see `GiveSkillXP` and `StageSkillAwards`) and are slept on here: a little each bed tick, all at once when the character passes out or comes back from a long enough absence. Death costs a share of whatever was not slept on yet.
---@realm server

--- Sets the practice a character holds in a skill, clamped to its cap.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param value number
---@return boolean success
function marauth.progression:SetPractice(character, skillID, value)
    if ( !self.skill:Get(skillID) or !istable(character) ) then return false end

    value = math.Clamp(math.floor(tonumber(value) or 0), 0, self:GetPracticeCap(character, skillID))

    local previous = self:GetPractice(character, skillID)
    if ( value == previous ) then return true end

    character.data = character.data or {}
    character.data[MARAUTH_DATA_SKILL_PRACTICE_PREFIX .. skillID] = value
    self:Push(character, { practice = { [skillID] = value } })

    hook.Run("OnSkillPracticeChanged", character, skillID, value, previous)
    self:MarkDirty(character)

    return true
end

--- Adds practice to a skill. Anything past the cap is lost.
---@realm server
---@param character CHARACTER
---@param skillID string
---@param amount number Experience already scaled by every rate.
---@return boolean success
function marauth.progression:AddPractice(character, skillID, amount)
    return self:SetPractice(character, skillID, self:GetPractice(character, skillID) + math.max(0, math.floor(tonumber(amount) or 0)))
end

--- Sleeps on practice: takes a share of what each skill holds and pays `quality` of it as experience.
---@realm server
---@param character CHARACTER
---@param fraction number Share of each skill's practice slept on, 0 to 1.
---@param quality number Experience paid per point of practice slept on.
---@param minimum? number Least practice slept on per skill, so the last few points do not linger.
---@param reason string `bed`, `passedOut` or `offline`, passed to `OnSkillsConsolidated`.
---@return table gains Skill id to experience gained.
function marauth.progression:Consolidate(character, fraction, quality, minimum, reason)
    local gains = {}
    if ( !istable(character) ) then return gains end

    fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)
    quality = math.max(0, tonumber(quality) or 0)

    for _, skill in ipairs(self.skill:GetAll()) do
        local held = self:GetPractice(character, skill.id)
        if ( held <= 0 ) then continue end

        local take = math.min(held, math.max(math.ceil(held * fraction), math.floor(tonumber(minimum) or 0)))
        local gain = math.floor(take * quality)
        self:SetPractice(character, skill.id, held - take)

        if ( gain > 0 ) then
            self:SetSkillXP(character, skill.id, self.skill:GetXP(character, skill.id) + gain)
            gains[skill.id] = gain
        end
    end

    if ( next(gains) ) then
        hook.Run("OnSkillsConsolidated", character, gains, reason)
    end

    return gains
end

--- Takes a share of every skill's practice away.
---@realm server
---@param character CHARACTER
---@param fraction number
---@return table losses Skill id to practice lost.
function marauth.progression:LosePractice(character, fraction)
    local losses = {}
    fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)

    for _, skill in ipairs(self.skill:GetAll()) do
        local held = self:GetPractice(character, skill.id)
        local lost = math.ceil(held * fraction)

        if ( lost > 0 ) then
            self:SetPractice(character, skill.id, held - lost)
            losses[skill.id] = lost
        end
    end

    return losses
end

--- Sends one notification per skill in a gains or losses table, each packed as `key` with the amount as `{1}` and the skill's name as `{2}`, so every sentence is a single phrase the client translates.
---@realm server
---@param client Player
---@param key string Phrase key taking the amount and the skill name.
---@param amounts table Skill id to amount.
---@param notifyType number Notification type, such as `MARAUTH_TYPE_NOTICE`.
local function notifySkillAmounts(client, key, amounts, notifyType)
    for id, amount in SortedPairs(amounts) do
        local skill = marauth.progression.skill:Get(id)
        client:Notify(marauth.language:Pack(key, string.Comma(amount), skill and skill.name or id), notifyType)
    end
end

--- Whether a character holds any practice at all.
---@realm server
---@param character CHARACTER
---@return boolean
function marauth.progression:HasPractice(character)
    for _, skill in ipairs(self.skill:GetAll()) do
        if ( self:GetPractice(character, skill.id) > 0 ) then return true end
    end

    return false
end

--- Sleeps on all practice when a character loads after being away for `MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS`, at the offline quality. A shorter absence keeps the practice for later.
---@realm server
---@param character CHARACTER
function marauth.progression:ConsolidateOffline(character)
    local lastSeen = tonumber(character:GetStoredSyncVar(MARAUTH_DATA_PRACTICE_LAST_SEEN, nil))
    if ( !lastSeen ) then return end

    character.data[MARAUTH_DATA_PRACTICE_LAST_SEEN] = nil

    if ( os.time() - lastSeen < (tonumber(MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS) or 1800) ) then return end

    local gains = self:Consolidate(character, 1, MARAUTH_CONFIG_PRACTICE_QUALITY_OFFLINE, 0, "offline")
    if ( !next(gains) ) then return end

    local client = character:GetPlayer()

    timer.Simple(5, function()
        if ( IsValid(client) and client:GetCharacter() == character ) then
            notifySkillAmounts(client, "progression.practice.offline", gains, MARAUTH_TYPE_SUCCESS)
        end
    end)
end

--- Notes when a character with practice stops being played, so their next load can tell how long they were away.
---@realm server
---@param character CHARACTER
local function RememberLastSeen(character)
    if ( !istable(character) or !marauth.progression:HasPractice(character) ) then return end

    character.data = character.data or {}
    character.data[MARAUTH_DATA_PRACTICE_LAST_SEEN] = os.time()
    marauth.progression:MarkDirty(character)
end

hook.Add("PreCharacterUnloaded", "marauth.progression.practice", function(client, character)
    RememberLastSeen(character)
end)

hook.Add("PlayerDisconnected", "marauth.progression.practice", function(client)
    if ( !IsValid(client) ) then return end

    RememberLastSeen(client:GetCharacter())
end)

-- A bed tick sleeps on part of the practice. A fed and watered sleeper keeps more of it.
hook.Add("OnPlayerSleepTick", "marauth.progression.practice", function(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local quality = MARAUTH_CONFIG_PRACTICE_QUALITY_BED
    local fed = tonumber(MARAUTH_CONFIG_PRACTICE_WELL_FED_LEVEL) or 50
    if ( marauth.needs and !marauth.needs:IsIgnored(character)
        and marauth.needs:GetLevel(character, MARAUTH_NEED_HUNGER) >= fed and marauth.needs:GetLevel(character, MARAUTH_NEED_THIRST) >= fed ) then
        quality = MARAUTH_CONFIG_PRACTICE_QUALITY_WELL_RESTED
    end

    marauth.progression:Consolidate(character, MARAUTH_CONFIG_PRACTICE_BED_FRACTION, quality, MARAUTH_CONFIG_PRACTICE_BED_MINIMUM, "bed")
end)

-- Passing out is sleep of a kind: all of it is slept on, but badly.
hook.Add("OnPlayerPassedOut", "marauth.progression.practice", function(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local gains = marauth.progression:Consolidate(character, 1, MARAUTH_CONFIG_PRACTICE_QUALITY_PASSED_OUT, 0, "passedOut")
    if ( next(gains) ) then
        notifySkillAmounts(client, "progression.practice.passedout", gains, MARAUTH_TYPE_NOTICE)
    end
end)

hook.Add("PlayerDeath", "marauth.progression.practice", function(client)
    local character = IsValid(client) and client:GetCharacter()
    if ( !istable(character) ) then return end

    local losses = marauth.progression:LosePractice(character, MARAUTH_CONFIG_PRACTICE_DEATH_LOSS)
    if ( next(losses) ) then
        notifySkillAmounts(client, "progression.practice.death", losses, MARAUTH_TYPE_WARNING)
    end
end)
