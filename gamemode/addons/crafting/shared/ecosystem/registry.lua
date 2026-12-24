marauth.gathering.types = marauth.gathering.types or {}
marauth.crafting.cooking.preparations = marauth.crafting.cooking.preparations or {}
marauth.crafting.cooking.cookware = marauth.crafting.cooking.cookware or {}

--- Registers a tool-bound resource type with shared stock and replenishment.
---@param id string
---@param definition table
---@return boolean
function marauth.gathering:RegisterType(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        return false
    end

    if ( !isstring(definition.output) or !isstring(definition.tool) ) then
        return false
    end

    local registered = table.Copy(definition)
    registered.id = id
    registered.count = math.max(1, math.floor(tonumber(registered.count) or 1))
    registered.stock = math.max(1, math.floor(tonumber(registered.stock) or 13))
    registered.level = math.max(1, math.floor(tonumber(registered.level) or 1))
    registered.duration = math.max(0, tonumber(registered.duration) or 2)
    registered.replenishDelay = math.max(0, tonumber(registered.replenishDelay) or 55)
    registered.replenishInterval = math.max(1, tonumber(registered.replenishInterval) or 10)
    self.types[id] = registered

    return true
end

--- Registers a food preparation transform independently of schema item definitions.
---@param id string
---@param definition table
---@return boolean
function marauth.crafting.cooking:RegisterPreparation(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        return false
    end

    if ( !isstring(definition.input) or !isstring(definition.output) ) then
        return false
    end

    self.preparations[id] = table.Copy(definition)

    return true
end

--- Registers reusable cookware and the recipe identifiers it supports.
---@param id string
---@param definition table
---@return boolean
function marauth.crafting.cooking:RegisterCookware(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) or !isstring(definition.item) ) then
        return false
    end

    self.cookware[id] = table.Copy(definition)

    if ( isfunction(self.ApplyCookware) ) then
        self:ApplyCookware(marauth.item:Get(definition.item))
    end

    return true
end

--- Resolves explicitly declared repair materials or ordinary materials from a crafting recipe.
---@param definition table
---@return table materials
function marauth.crafting.repair:GetMaterials(definition)
    if ( istable(definition.repairMaterials) ) then
        return table.Copy(definition.repairMaterials)
    end

    local result = {}
    for class, count in pairs(definition.craftingRecipe or {}) do
        local material = marauth.item:Get(class)
        if ( material and material.category == MARAUTH_ITEM_MATERIAL and !(definition.craftingGiveBack or {})[class] ) then
            result[class] = count
        end
    end

    return result
end

--- Prices a repair from ordinary material quantities and missing condition.
---@param definition table
---@param value number
---@param maximum number
---@return table costs
function marauth.crafting.repair:CalculateCost(definition, value, maximum)
    local result = {}
    if ( !isnumber(value) or !isnumber(maximum) or maximum <= 0 or value <= 0 or value >= maximum ) then
        return result
    end

    for class, count in pairs(self:GetMaterials(definition)) do
        local cost = math.floor(math.max(0, tonumber(count) or 0) * 0.5 * (1 - value / maximum))
        if ( cost > 0 ) then
            result[class] = cost
        end
    end

    return result
end
