--- Records what a character has earned or been barred from. Experience itself ticks far too often to record, so only the moments it adds up to are kept.
---@realm server

local logs = marauth.admin.logs

--- A skill's display name, keeping the id when the skill has none.
---@realm server
---@param skillID string
---@return string name
local function skillName(skillID)
    local skill = marauth.progression and marauth.progression.skill and marauth.progression.skill:Get(skillID)

    return istable(skill) and skill.name or tostring(skillID)
end

--- Records a skill level gained. A level going down is a staff correction, already recorded as their command.
---@realm server
---@param character table
---@param skillID string
---@param level number
---@param previous number
function logs:OnSkillLevelLogged(character, skillID, level, previous)
    if ( level <= previous or !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.skillId = tostring(skillID)
    payload.skillName = skillName(skillID)
    payload.level = level
    self:Add("skill_level_up", payload)
end

--- Records a skill milestone reached.
---@realm server
---@param character table
---@param skillID string
---@param milestone table
function logs:OnSkillMilestoneLogged(character, skillID, milestone)
    if ( !self:IsTrackedCharacter(character) or !istable(milestone) ) then return end

    local payload = self:CharacterRecord(character)
    payload.skillId = tostring(skillID)
    payload.skillName = skillName(skillID)
    payload.milestone = tostring(milestone.name or milestone.level)
    self:Add("skill_milestone", payload)
end

--- Records a faction level gained.
---@realm server
---@param character table
---@param faction table
---@param level number
---@param previous number
function logs:OnFactionLevelLogged(character, faction, level, previous)
    if ( level <= previous or !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.faction = tostring(istable(faction) and ( faction.name or faction.id ) or faction)
    payload.level = level
    self:Add("faction_level_up", payload)
end

--- Records a point pool crossing into another tier.
---@realm server
---@param character table
---@param poolID string
---@param tier number|string
---@param previous number|string
function logs:OnPointTierLogged(character, poolID, tier, previous)
    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:CharacterRecord(character)
    payload.poolId = tostring(poolID)
    payload.from = tostring(previous)
    payload.to = tostring(tier)
    self:Add("points_tier_changed", payload)
end

--- Records a whitelist decision on a character, by whoever made it.
---@realm server
---@param id string Log type id.
---@param character table
---@param whitelistID string
---@param granter Player|nil
function logs:RecordWhitelist(id, character, whitelistID, granter)
    if ( !self:IsTrackedCharacter(character) ) then return end

    local payload = self:AddCharacterTarget(self:StaffRecord(granter), character)
    payload.whitelistId = tostring(whitelistID)
    self:Add(id, payload)
end

--- Records a blacklist issued against an account.
---@realm server
---@param entry table
---@param issuer Player|nil
function logs:OnBlacklistAddedLogged(entry, issuer)
    if ( !istable(entry) ) then return end

    local payload = self:StaffRecord(issuer)
    payload.targetSteamId = entry.steamID64
    payload.targetName = self:OnlineName(entry.steamID64)
    payload.scope = entry.scope
    payload.blacklisted = entry.target
    payload.reason = self:ScrubText(entry.reason)
    payload.expiresAt = entry.expires
    self:Add("blacklist_added", payload)
end

--- Records a blacklist lifted from an account.
---@realm server
---@param steamID64 string
---@param scope string
---@param target string
---@param issuer Player|nil
function logs:OnBlacklistRemovedLogged(steamID64, scope, target, issuer)
    local payload = self:StaffRecord(issuer)
    payload.targetSteamId = steamID64
    payload.targetName = self:OnlineName(steamID64)
    payload.scope = scope
    payload.blacklisted = target
    self:Add("blacklist_removed", payload)
end

--- Records a tutorial finished for the first time.
---@realm server
---@param client Player
---@param tutorialID string
function logs:OnTutorialLogged(client, tutorialID)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.tutorialId = tostring(tutorialID)
    self:Add("tutorial_completed", payload)
end

--- Records a quiz result.
---@realm server
---@param client Player
---@param quizID string
---@param bPass boolean
function logs:OnQuizLogged(client, quizID, bPass)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.quizId = tostring(quizID)
    payload.passed = bPass == true
    self:Add("quiz_completed", payload)
end

logs:Listen("OnSkillLevelUp", "progression.skill", function(character, skillID, level, previous)
    logs:OnSkillLevelLogged(character, skillID, level, previous)
end)

logs:Listen("OnSkillMilestoneReached", "progression.milestone", function(character, skillID, milestone)
    logs:OnSkillMilestoneLogged(character, skillID, milestone)
end)

logs:Listen("OnFactionLevelUp", "progression.faction", function(character, faction, level, previous)
    logs:OnFactionLevelLogged(character, faction, level, previous)
end)

logs:Listen("OnPointTierChanged", "progression.points", function(character, poolID, tier, previous)
    logs:OnPointTierLogged(character, poolID, tier, previous)
end)

logs:Listen("OnCharacterWhitelistGranted", "progression.whitelist.granted", function(character, whitelistID, granter)
    logs:RecordWhitelist("whitelist_granted", character, whitelistID, granter)
end)

logs:Listen("OnCharacterWhitelistRevoked", "progression.whitelist.revoked", function(character, whitelistID, granter)
    logs:RecordWhitelist("whitelist_revoked", character, whitelistID, granter)
end)

logs:Listen("OnBlacklistAdded", "progression.blacklist.added", function(entry, issuer)
    logs:OnBlacklistAddedLogged(entry, issuer)
end)

logs:Listen("OnBlacklistRemoved", "progression.blacklist.removed", function(steamID64, scope, target, issuer)
    logs:OnBlacklistRemovedLogged(steamID64, scope, target, issuer)
end)

logs:Listen("MarauthTutorialCompleted", "progression.tutorial", function(client, tutorialID)
    logs:OnTutorialLogged(client, tutorialID)
end)

logs:Listen("OnQuizCompleted", "progression.quiz", function(client, quizID, bPass)
    logs:OnQuizLogged(client, quizID, bPass)
end)
