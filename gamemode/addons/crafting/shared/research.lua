local CRAFTING = marauth.crafting
CRAFTING.researchJournals = CRAFTING.researchJournals or {}
CRAFTING.researchMedium = CRAFTING.researchMedium or {}
CRAFTING.researchFailureCost = CRAFTING.researchFailureCost or {}
CRAFTING.researchTools = CRAFTING.researchTools or {}
CRAFTING.researchSubstitutes = CRAFTING.researchSubstitutes or {}
CRAFTING.researchSupplyNames = CRAFTING.researchSupplyNames or {}

-- What a design is called before the experiment that names it, by recipe category.
local CATEGORY_NOUNS = {
    Ammunition = "@crafting.noun.ammunition",
    Clothing = "@crafting.noun.garment",
    Components = "@crafting.noun.component",
    Electronics = "@crafting.noun.device",
    Firearms = "@crafting.noun.firearm",
    Medical = "@crafting.noun.medical",
    Melee = "@crafting.noun.weapon",
    Tools = "@crafting.noun.tool",
}

--- Sets what every experiment needs on top of its design's parts: the medium it is drawn on, which a working experiment uses up, the share of it a failed one uses up, and the tools it is drawn with, which are never used up but are worn under `MARAUTH_DURABILITY_CONTEXT_TOOL`. The first three are item class to count maps. `substitutes` lets other classes stand in for a supply class, keyed by that class: `{ name = "Any paper", classes = { "paper_lined" } }`, where `name` is what the research page calls the supply. Shared, so the research panel can show players all of it up front.
---@realm shared
---@param medium table
---@param failureCost? table Defaults to the whole medium.
---@param tools? table
---@param substitutes? table
function CRAFTING:SetResearchMedium(medium, failureCost, tools, substitutes)
    self.researchMedium = istable(medium) and table.Copy(medium) or {}
    self.researchFailureCost = istable(failureCost) and table.Copy(failureCost) or table.Copy(self.researchMedium)
    self.researchTools = istable(tools) and table.Copy(tools) or {}
    self.researchSubstitutes = {}
    self.researchSupplyNames = {}

    for class, substitute in pairs(istable(substitutes) and substitutes or {}) do
        if ( !isstring(class) or !istable(substitute) ) then continue end

        local accepted = { [class] = true }
        for _, other in ipairs(istable(substitute.classes) and substitute.classes or {}) do
            if ( isstring(other) ) then accepted[other] = true end
        end

        self.researchSubstitutes[class] = accepted
        self.researchSupplyNames[class] = isstring(substitute.name) and substitute.name or nil
    end
end

--- The item classes that count as a supply class: the class itself and every class set to stand in for it.
---@realm shared
---@param class string
---@return table accepted Set of item classes.
function CRAFTING:GetResearchSupplyClasses(class)
    return self.researchSubstitutes[class] or { [class] = true }
end

--- What the research page calls a supply class when other classes stand in for it, such as "Any paper", or nil.
---@realm shared
---@param class string
---@return string|nil name
function CRAFTING:GetResearchSupplyName(class)
    return self.researchSupplyNames[class]
end

--- Whether an item class is part of every experiment's medium or tools, or stands in for one of them, and so can never be one of a design's parts.
---@realm shared
---@param class string
---@return boolean
function CRAFTING:IsResearchSupply(class)
    if ( self.researchMedium[class] != nil or self.researchTools[class] != nil ) then return true end

    for _, accepted in pairs(self.researchSubstitutes) do
        if ( accepted[class] ) then return true end
    end

    return false
end

--- Resolves the blueprint that unlocks the recipe crafting an item class, or nil when that item needs no blueprint.
---@realm shared
---@param class string
---@return string|nil blueprintID
---@return table|nil blueprint
function CRAFTING:GetBlueprintForItem(class)
    local recipe = isstring(class) and self:GetRecipe(class) or nil
    local id = recipe and recipe.blueprint
    local blueprint = id and self.blueprints[id]
    if ( !blueprint ) then return nil end

    return id, blueprint
end

--- Resolves the skill and level a blueprint's research or reverse engineering needs: the recipe's skill, `MARAUTH_CONFIG_RESEARCH_LEVEL_OFFSET` levels under the recipe's own requirement.
---@realm shared
---@param blueprintID string
---@return string|nil skillID
---@return number level
function CRAFTING:GetResearchRequirement(blueprintID)
    local blueprint = self.blueprints[blueprintID]
    local recipe = blueprint and self:GetRecipe(blueprint.recipe)
    if ( !recipe ) then return nil, 1 end

    local offset = math.max(0, math.floor(tonumber(MARAUTH_CONFIG_RESEARCH_LEVEL_OFFSET) or 10))

    return recipe.craftingSkill, math.max(1, (recipe.craftingSkillLevel or 1) - offset)
end

--- Whether a character's skill is high enough to research or reverse engineer a blueprint.
---@realm shared
---@param character table
---@param blueprintID string
---@return boolean bAllowed
---@return number level The level it needs.
---@return string|nil skillID
function CRAFTING:CanResearch(character, blueprintID)
    local skillID, level = self:GetResearchRequirement(blueprintID)
    if ( !istable(character) ) then return false, level, skillID end
    if ( !skillID ) then return true, level, nil end

    return character:GetSkillLevel(skillID) >= level, level, skillID
end

--- Names a design the way the journal does before it is identified: "unknown firearm design".
---@realm shared
---@param category? string Recipe category.
---@return string
function CRAFTING:GetUnknownDesignName(category)
    return marauth.language:Pack("crafting.design.unknown", self:GetUnknownDesignNoun(category))
end

--- The noun a design is called by before it is identified, such as `firearm`, as a phrase reference.
---@realm shared
---@param category? string Recipe category.
---@return string noun
function CRAFTING:GetUnknownDesignNoun(category)
    return CATEGORY_NOUNS[category] or "@crafting.noun.design"
end

--- Reads a character's research journal: designs they have made progress on, keyed by blueprint id. The server holds it in the crafting state; the owner holds a mirror.
---@realm shared
---@param character table
---@return table journal
function CRAFTING:GetResearchJournal(character)
    if ( !istable(character) ) then return {} end

    if ( SERVER ) then
        local state = self.states[character:GetID()]
        return state and state.research or {}
    end

    return self.researchJournals[character:GetID()] or {}
end

--- Describes what a journal knows about one part's amount: "x3", "2 to 4", "3 or more", "up to 2" or "amount unknown".
---@realm shared
---@param part table Journal part with optional `count`, `min` and `max`.
---@return string
function CRAFTING:DescribeResearchAmount(part)
    if ( !istable(part) ) then return "@crafting.amount.unknown" end
    if ( part.count ) then return marauth.language:Pack("crafting.amount.count", part.count) end

    if ( part.min and part.max ) then
        return part.min == part.max and marauth.language:Pack("crafting.amount.count", part.min) or marauth.language:Pack("crafting.amount.range", part.min, part.max)
    end

    if ( part.min ) then return marauth.language:Pack("crafting.amount.atleast", part.min) end
    if ( part.max ) then return marauth.language:Pack("crafting.amount.atmost", part.max) end

    return "@crafting.amount.unknown"
end
