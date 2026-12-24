--- Wires the framework's existing server-side success points to skill experience. Every award is data-driven: the lootable type, the item definition or the crafting recipe names the amount, and the skill is either named on the same definition or taken from `MARAUTH_CONFIG_SKILL_*`. Nothing here hardcodes a skill that must exist, so a schema registering none simply gets no awards rather than a wall of warnings.
---@realm server

-- Resolves the skill an award should credit: whatever the definition named, else the configured default for that kind of activity. Returns nil when the default is switched off or no skill is registered under the resolved id, which is the signal to skip the award entirely.
local function resolveSkill(named, fallback)
    local skillID = isstring(named) and named or fallback
    if ( !isstring(skillID) or skillID == "" ) then return nil end
    if ( !marauth.progression.skill:Get(skillID) ) then return nil end

    return skillID
end

local function awardTo(client, skillID, amount)
    if ( !skillID or !marauth.util:IsValidPlayer(client) ) then return end

    amount = math.floor(tonumber(amount) or 0)
    if ( amount <= 0 ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    character:GiveSkillXP(skillID, amount)
end

--- Credits scavenging experience for a searched container. Only a container that actually re-rolled its contents pays out: without that a player could stand at one emptied crate and farm the search verb.
---@realm server
---@param client Player
---@param entity Entity
---@param record table
---@param bFresh boolean Whether the container refilled on this search.
function marauth.progression:AwardLootableSearch(client, entity, record, bFresh)
    if ( !bFresh ) then return end

    local typeDef = marauth.lootable:ResolveType(entity)
    if ( !istable(typeDef) ) then return end

    awardTo(client, resolveSkill(typeDef.scavengeSkill, MARAUTH_CONFIG_SKILL_SCAVENGING), typeDef.scavengeXP)
end

--- Credits experience for an applied item use, skipping explicitly failed applications. Awards are keyed off the definition declaring an amount rather than off a category.
---@realm server
---@param client Player
---@param definition table The item definition that was used.
---@param bApplied? boolean Whether the item was successfully applied; omitted values preserve legacy awards.
function marauth.progression:AwardItemUse(client, definition, bApplied)
    if ( bApplied == false ) then return end
    if ( !istable(definition) ) then return end

    awardTo(client, resolveSkill(definition.healingSkill, MARAUTH_CONFIG_SKILL_HEALING), definition.healingXP)
end

--- Credits crafting experience for a completed craft, against whichever skill the item declares. This is the entry point a crafting implementation calls once the item has actually been produced; nothing in the framework calls it yet.
---@realm server
---@param character CHARACTER
---@param definition table The item definition that was crafted.
---@return boolean bAwarded
function marauth.progression:AwardCraft(character, definition)
    if ( !istable(character) or !istable(definition) ) then return false end

    local skillID = resolveSkill(definition.craftingSkill, nil)
    if ( !skillID ) then return false end

    local amount = math.floor(tonumber(definition.craftingXP) or 0)
    if ( amount <= 0 ) then return false end

    return character:GiveSkillXP(skillID, amount)
end

hook.Add("OnLootableSearched", "marauth.progression.scavenging", function(client, entity, record, bFresh)
    marauth.progression:AwardLootableSearch(client, entity, record, bFresh)
end)

hook.Add("OnItemUsed", "marauth.progression.healing", function(client, definition, entry, rowID, bApplied)
    marauth.progression:AwardItemUse(client, definition, bApplied)
end)
