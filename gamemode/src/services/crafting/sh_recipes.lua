local CRAFTING = marauth.crafting
CRAFTING.blueprints = CRAFTING.blueprints or {}
CRAFTING.knownBlueprints = CRAFTING.knownBlueprints or {}
CRAFTING.escrowToolCounts = CRAFTING.escrowToolCounts or {}
CRAFTING.recipes.test_recipe = nil

--- Validates authored item manifests before they can enter an inventory transaction.
local function validManifest(manifest)
    if ( !istable(manifest) ) then
        return false
    end

    for class, count in pairs(manifest) do
        if ( !isstring(class) or class == "" or !isnumber(count) or count < 1 or count > 1024 or count != math.floor(count) ) then
            return false
        end
    end

    return true
end

--- Registers explicit consumed inputs, reusable tools, outputs and compatible station groups.
---@realm shared
---@param id string
---@param definition table
---@param source? string Owning content package for selective rebuilds.
---@return boolean success
function CRAFTING:RegisterRecipe(id, definition, source)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        return false
    end

    local recipe = table.Copy(definition)
    recipe.id = id
    recipe.uniqueID = id
    recipe.source = source or recipe.source or "framework"
    recipe.name = recipe.name or id
    recipe.ingredients = recipe.ingredients or {}
    recipe.tools = recipe.tools or {}
    recipe.scalableInputs = recipe.scalableInputs or {}
    recipe.outputs = recipe.outputs or { [id] = 1 }
    recipe.returns = recipe.returns or {}
    recipe.returnInputs = recipe.returnInputs or {}
    recipe.workbenches = recipe.workbenches or {}

    for _, manifest in ipairs({recipe.ingredients, recipe.tools, recipe.outputs, recipe.returns}) do
        if ( !validManifest(manifest) ) then
            return false
        end
    end

    if ( table.IsEmpty(recipe.outputs) or !istable(recipe.scalableInputs) or !istable(recipe.returnInputs) or !istable(recipe.workbenches) ) then
        return false
    end

    recipe.duration = math.max(1, tonumber(recipe.duration) or 5)
    recipe.craftingSkillLevel = math.max(1, math.floor(tonumber(recipe.craftingSkillLevel) or 1))
    recipe.craftingXP = math.max(0, math.floor(tonumber(recipe.craftingXP) or 0))
    for _, value in ipairs({recipe.duration, recipe.craftingSkillLevel, recipe.craftingXP}) do
        if ( value != value or value == math.huge ) then
            return false
        end
    end

    self.recipes[id] = recipe

    return true
end

--- Removes one package's previous recipes and blueprint definitions before an idempotent rebuild.
---@realm shared
---@param source string
function CRAFTING:RemoveRecipesBySource(source)
    for id, recipe in pairs(self.recipes) do
        if ( recipe.source == source ) then
            self.recipes[id] = nil
        end
    end

    for id, blueprint in pairs(self.blueprints) do
        if ( blueprint.source == source ) then
            self.blueprints[id] = nil
        end
    end
end

--- Validates item, skill, blueprint and station references after all content registries finish loading.
---@realm shared
---@param source? string
---@return table issues Array of structured validation failures.
function CRAFTING:ValidateRecipes(source)
    local issues = {}
    for id, recipe in pairs(self.recipes) do
        if ( !source or recipe.source == source ) then
            recipe.bInvalid = false
            local function fail(field, reference)
                recipe.bInvalid = true
                issues[#issues + 1] = {recipeID = id, field = field, reference = reference, code = "UNRESOLVED_REFERENCE"}
            end

            for _, field in ipairs({"ingredients", "tools", "outputs", "returns"}) do
                for class in pairs(recipe[field]) do
                    local definition = marauth.item:Get(class)
                    if ( !definition or rawget(definition, "isBase") == true ) then
                        fail(field, class)
                    end
                end
            end

            for stationID in pairs(recipe.workbenches) do
                if ( !self:GetWorkbench(stationID) ) then
                    fail("workbenches", stationID)
                end
            end

            if ( table.IsEmpty(recipe.workbenches) ) then
                fail("workbenches", "none")
            end

            if ( recipe.craftingSkill and !marauth.progression.skill:Get(recipe.craftingSkill) ) then
                fail("craftingSkill", recipe.craftingSkill)
            end

            if ( recipe.blueprint and !self.blueprints[recipe.blueprint] ) then
                fail("blueprint", recipe.blueprint)
            end

            for class, inputClass in pairs(recipe.returnInputs) do
                if ( !recipe.returns[class] or !recipe.ingredients[inputClass] ) then
                    fail("returnInputs", class)
                end
            end

            for class in pairs(recipe.scalableInputs) do
                if ( !recipe.ingredients[class] ) then
                    fail("scalableInputs", class)
                end
            end
        end
    end

    return issues
end

--- Registers a blueprint without granting it to any character.
---@realm shared
---@param id string
---@param definition table
---@param source? string
---@return boolean success
function CRAFTING:RegisterBlueprint(id, definition, source)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        return false
    end

    self.blueprints[id] = table.Copy(definition)
    self.blueprints[id].id = id
    self.blueprints[id].source = source or definition.source or "framework"

    return true
end

--- Returns the registered recipe map.
---@realm shared
---@return table
function CRAFTING:GetRecipes()
    return self.recipes
end

--- Resolves a recipe identity.
---@realm shared
---@param id string
---@return table|nil
function CRAFTING:GetRecipe(id)
    return self.recipes[id]
end

--- Prices raw inputs from the configured starting multiplier down to the authored recipe at the skill ceiling.
---@realm shared
---@param level number
---@param maxLevel? number
---@return number multiplier
function CRAFTING:GetCostMultiplier(level, maxLevel)
    maxLevel = math.max(2, math.floor(tonumber(maxLevel) or 99))
    level = math.Clamp(math.floor(tonumber(level) or 1), 1, maxLevel)
    local startMultiplier = math.max(1, tonumber(MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER) or 2)

    return startMultiplier - (startMultiplier - 1) * (level - 1) / (maxLevel - 1)
end

--- Converts item recipe declarations while separating returned same-instance tools.
---@realm shared
---@param definition table
---@return table|nil recipe
function CRAFTING:NormalizeItem(definition)
    if ( !istable(definition) or !istable(definition.craftingRecipe) or table.IsEmpty(definition.craftingRecipe) ) then
        return nil
    end

    local ingredients = table.Copy(definition.craftingRecipe)
    local tools = table.Copy(definition.craftingTools or {})
    local returns = table.Copy(definition.craftingGiveBack or {})
    local returnInputs = table.Copy(definition.craftingReturnInputs or {})
    for class, count in pairs(returns) do
        if ( ingredients[class] == count ) then
            local inputDefinition = marauth.item:Get(class)
            if ( tools[class] or inputDefinition and inputDefinition.craftingReusableTool == true ) then
                tools[class] = count
                ingredients[class] = nil
                returns[class] = nil
            else
                returnInputs[class] = class
            end
        end
    end

    return {
        name = definition.name,
        description = definition.description,
        model = definition.model,
        category = definition.craftingCategory or definition.category,
        ingredients = ingredients,
        tools = tools,
        returns = returns,
        returnInputs = returnInputs,
        scalableInputs = table.Copy(definition.craftingScalableInputs or {}),
        outputs = { [definition.id] = math.max(1, math.floor(tonumber(definition.craftingOutputCount) or 1)) },
        craftingSkill = definition.craftingSkill,
        craftingSkillLevel = definition.craftingSkillLevel,
        craftingXP = definition.craftingXP,
        blueprint = definition.craftingBlueprint,
        workbenches = table.Copy(definition.craftingWorkbenches or { [definition.craftingSkill or "crafting"] = true }),
        duration = definition.craftTime or 5,
    }
end

--- Reads the character's owner-only blueprint mirror. A blueprint also counts as known when the character learned any id listed in its `aliases`, so designs merged into one blueprint keep what characters already studied.
---@realm shared
---@param character table
---@param id string
---@return boolean known
function CRAFTING:KnowsBlueprint(character, id)
    local known = self.knownBlueprints[character:GetID()] or {}
    if ( known[id] == true ) then return true end

    local blueprint = self.blueprints[id]
    for _, alias in ipairs(blueprint and blueprint.aliases or {}) do
        if ( known[alias] == true ) then return true end
    end

    return false
end

--- Quotes final costs and eligibility without mutating inventory state.
---@realm shared
---@param character table
---@param recipeID string
---@param stationID string
---@return boolean allowed
---@return table|nil quote
---@return string|nil code
function CRAFTING:Quote(character, recipeID, stationID, stationKey)
    local recipe = self:GetRecipe(recipeID)
    if ( !recipe ) then
        return false, nil, "UNKNOWN_RECIPE"
    end

    if ( !istable(character) ) then
        return false, nil, "NO_CHARACTER"
    end

    local level = recipe.craftingSkill and character:GetSkillLevel(recipe.craftingSkill) or 1
    local maxLevel = recipe.craftingSkill and marauth.progression.skill:GetMaxLevel(recipe.craftingSkill) or 99
    local quote = {
        recipeID = recipeID,
        ingredients = {},
        tools = table.Copy(recipe.tools),
        outputs = table.Copy(recipe.outputs),
        returns = table.Copy(recipe.returns),
        missing = {},
        duration = recipe.duration,
        skill = recipe.craftingSkill,
        requiredLevel = recipe.craftingSkillLevel,
        level = level,
        costMultiplier = self:GetCostMultiplier(level, maxLevel),
    }

    for class, count in pairs(recipe.ingredients) do
        quote.ingredients[class] = math.ceil(count * (recipe.scalableInputs[class] and quote.costMultiplier or 1))
    end

    for class, inputClass in pairs(recipe.returnInputs) do
        if ( quote.returns[class] and recipe.ingredients[inputClass] ) then
            quote.returns[class] = math.ceil(quote.returns[class] * quote.ingredients[inputClass] / recipe.ingredients[inputClass])
        end
    end

    local code

    if ( recipe.bInvalid ) then
        code = "INVALID_RECIPE"
    end

    if ( !recipe.workbenches[stationID] ) then
        code = code or "WRONG_STATION"
    end

    if ( level < recipe.craftingSkillLevel ) then
        code = code or "SKILL_REQUIRED"
    end

    if ( recipe.blueprint and !self:KnowsBlueprint(character, recipe.blueprint) ) then
        code = code or "BLUEPRINT_REQUIRED"
    end

    local escrow = SERVER and (self.escrowToolCounts[character:GetID()] or {}) or (self.escrowTools or {})
    if ( SERVER and stationKey ) then
        escrow = {}
        for _, tool in ipairs((self.states[character:GetID()] or {}).tools or {}) do
            if ( tool.stationKey == stationKey ) then escrow[tool.class] = (escrow[tool.class] or 0) + 1 end
        end
    end

    local requirements = table.Copy(quote.ingredients)
    for class, count in pairs(quote.tools) do
        requirements[class] = (requirements[class] or 0) + math.max(0, count - (escrow[class] or 0))
    end

    for class, count in pairs(requirements) do
        local available = 0
        for id, entry in pairs(character.inventory and character.inventory.items or {}) do
            local data = SERVER and marauth.item.row:GetData(tonumber(id)) or entry.data or {}
            local bIssued = data.bIssued == true or CLIENT and (self.issuedRows or {})[tonumber(id)] == true
            if ( entry.class == class and !bIssued and !marauth.durability:IsBroken(tonumber(id)) ) then
                available = available + 1
            end
        end

        local missing = math.max(0, count - available)
        if ( missing > 0 ) then
            quote.missing[class] = missing
            code = code or "MISSING_MATERIALS"
        end
    end

    quote.reason = code

    return code == nil, quote, code
end
