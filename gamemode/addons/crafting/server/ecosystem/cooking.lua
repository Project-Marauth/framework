--- Performs a registered preparation transform on an exact ingredient row.
---@param client Player
---@param station Entity
---@param preparationID string
---@param rowID number
---@return boolean
function marauth.crafting.cooking:Prepare(client, station, preparationID, rowID)
    local preparation = self.preparations[preparationID]
    if ( !preparation ) then
        return false
    end

    local ecosystem = marauth.crafting.ecosystem
    local function Check(actor, character, inventory)
        local definition = ecosystem:GetRow(inventory, rowID)
        return definition and definition.id == preparation.input
            and ecosystem:CanUseStation(actor, station, preparation.station or "food_preparation")
            and (!preparation.skill or character:GetSkillLevel(preparation.skill) >= (preparation.level or 1))
    end

    return ecosystem:Begin(client, preparation.duration or 3, "@crafting.progress.prepare", Check, function(actor, character, inventory)
        local spec = {remove = {rowID}, give = {{class = preparation.output, count = preparation.count or 1}}}
        ecosystem:StageAward(spec, character, preparation.skill, preparation.xp)

        inventory:Exchange(spec, function(bSuccess, result, code)
            ecosystem:Reply(actor, bSuccess, bSuccess and "@crafting.cook.prepared" or code)
        end)
    end)
end

--- Resolves a composed meal from verified ingredient definitions and the character's cooking level.
---@param character table
---@param food table
---@param drink? table
---@param title string
---@param extra? table
---@return table data
function marauth.crafting.cooking:BuildMealData(character, food, drink, title, extra)
    local level = character:GetSkillLevel(self.skill or "cooking")
    local multiplier = 1 + math.max(0, tonumber(self.mealBenefit) or 0.2)
    local hunger = (tonumber(food.hunger) or 0) + (tonumber(drink and drink.hunger) or 0) + (tonumber(extra and extra.hunger) or 0)
    local thirst = (tonumber(food.thirst) or 0) + (tonumber(drink and drink.thirst) or 0) + (tonumber(extra and extra.thirst) or 0)

    return {
        mealTitle = title,
        mealHunger = math.Clamp(hunger > 0 and hunger * multiplier or hunger, -100, 100),
        mealThirst = math.Clamp(thirst > 0 and thirst * multiplier or thirst, -100, 100),
        mealSourceFood = food.id,
        mealSourceDrink = drink and drink.id or nil,
        mealSourceExtra = extra and extra.id or nil,
        mealLevel = level,
    }
end

--- Composes verified food and optional drink into one named per-row meal.
---@param client Player
---@param station Entity
---@param foodRowID number
---@param drinkRowID? number
---@param title string
---@param extraRowID? number
---@return boolean
function marauth.crafting.cooking:ComposeMeal(client, station, foodRowID, drinkRowID, title, extraRowID)
    if ( !isstring(title) ) then
        return false
    end

    title = string.Trim(title):gsub("[%c]", "")
    if ( title == "" or #title > 64 or !isstring(self.mealClass) or !marauth.item:Get(self.mealClass) ) then
        return false
    end

    if ( drinkRowID != nil and drinkRowID == foodRowID ) then
        return false
    end

    if ( extraRowID != nil and (extraRowID == foodRowID or extraRowID == drinkRowID) ) then
        return false
    end

    local ecosystem = marauth.crafting.ecosystem
    local function Check(actor, character, inventory)
        if ( !ecosystem:CanUseStation(actor, station, self.mealStation or "food_preparation") ) then
            return false
        end

        local food, data = ecosystem:GetRow(inventory, foodRowID)
        if ( !food or !food.bMealFood or data.mealTitle ) then
            return false
        end

        if ( drinkRowID != nil ) then
            local drink, drinkData = ecosystem:GetRow(inventory, drinkRowID)
            if ( !drink or !drink.bMealDrink or drinkData.mealTitle ) then
                return false
            end
        end

        if ( extraRowID != nil ) then
            if ( character:GetSkillLevel(self.skill or "cooking") < (self.extraLevel or 90) ) then
                return false
            end

            local extra, extraData = ecosystem:GetRow(inventory, extraRowID)
            if ( !extra or !extra.bMealExtra or extraData.mealTitle ) then
                return false
            end
        end

        return true
    end

    return ecosystem:Begin(client, self.mealDuration or 3, "@crafting.progress.meal", Check, function(actor, character, inventory)
        local food = ecosystem:GetRow(inventory, foodRowID)
        local drink = drinkRowID and ecosystem:GetRow(inventory, drinkRowID) or nil
        local extra = extraRowID and ecosystem:GetRow(inventory, extraRowID) or nil
        local remove = {foodRowID}
        if ( drinkRowID ) then
            remove[#remove + 1] = drinkRowID
        end

        if ( extraRowID ) then
            remove[#remove + 1] = extraRowID
        end

        local give = {{class = self.mealClass, count = 1, data = self:BuildMealData(character, food, drink, title, extra)}}
        local packaging = {}
        local ingredients = {food}
        if ( drink ) then
            ingredients[#ingredients + 1] = drink
        end

        if ( extra ) then
            ingredients[#ingredients + 1] = extra
        end

        for _, definition in ipairs(ingredients) do
            for class, count in pairs(definition.useResult or {}) do
                packaging[class] = (packaging[class] or 0) + count
            end
        end

        for class, count in pairs(packaging) do
            give[#give + 1] = {class = class, count = count}
        end

        local spec = {remove = remove, give = give}
        ecosystem:StageAward(spec, character, self.skill or "cooking", self.mealXP or 0)

        inventory:Exchange(spec, function(bSuccess, result, code)
            ecosystem:Reply(actor, bSuccess, bSuccess and "@crafting.cook.meal" or code)
        end)
    end)
end
