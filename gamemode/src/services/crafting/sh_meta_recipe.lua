marauth.crafting = marauth.crafting or {}
marauth.crafting.workbenches = marauth.crafting.workbenches or {}
marauth.crafting.recipes = marauth.crafting.recipes or {}

local RECIPE = {}
RECIPE.__index = RECIPE

RECIPE.name = "@crafting.recipe.undefined.name"
RECIPE.description = "@crafting.recipe.undefined.description"
RECIPE.model = Model("models/props_lab/huladoll.mdl")

RECIPE.workbench = ""
--[[
RECIPE.workbench = {
    ["test"] = true,
    ["weapon"] = true,
}
]]

function RECIPE:GetName()
    return marauth.language:Translate(self.name)
end

function RECIPE:GetDescription()
    return marauth.language:Translate(self.description)
end

function RECIPE:GetModel()
    return self.model
end

RECIPE.iconTable = {
    offset = Vector(0, 0, 0),
    angleOffset = Angle(0, 0, 0),
    fov = 60,
    material = "",
    subMaterials = {
        [0] = "",
    },
    bodygroups = {
        -- Bodygroup name mapped to its value.
        [""] = 1,
    },
    color = Color(255, 255, 255, 255),
}

function RECIPE:GetIconTable()
    return self.iconTable
end

function RECIPE:GetAvailableWorkbenches()
    return self.workbench
end

-- The skill a recipe is gated behind, named the same way an item definition names it (`ITEM.craftingSkill` / `ITEM.craftingSkillLevel`) so one gate reads both shapes. Leave unset for a recipe anyone may attempt.
RECIPE.craftingSkill = nil
RECIPE.craftingSkillLevel = 0

--- The skill level this recipe demands, 0 when it is ungated.
---@realm shared
---@return number level
function RECIPE:GetRequiredSkillLevel()
    return math.max(0, math.floor(tonumber(self.craftingSkillLevel) or 0))
end

--- Checks the recipe's progression gate; server submission separately validates stations, knowledge, inventory and queue eligibility.
---@realm shared
---@param client Player
---@return boolean bCan
function RECIPE:CanCraft(client)
    if ( !IsValid(client) ) then return false end

    local bAllowed = marauth.progression.skill:CanUseRecipe(client:GetCharacter(), self)

    return bAllowed
end

function RECIPE:OnStartCrafting(client)
end

function RECIPE:OnFinishCrafting(client)
end

function RECIPE:Register()
    return marauth.crafting:RegisterRecipe(self.uniqueID, self)
end

marauth.crafting.meta_recipe = RECIPE
