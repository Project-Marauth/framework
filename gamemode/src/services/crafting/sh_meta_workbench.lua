marauth.crafting = marauth.crafting or {}
marauth.crafting.workbenches = marauth.crafting.workbenches or {}
marauth.crafting.recipes = marauth.crafting.recipes or {}

local WORKBENCH = {}
WORKBENCH.__index = WORKBENCH

WORKBENCH.name = "@crafting.workbench.undefined.name"
WORKBENCH.description = "@crafting.workbench.undefined.description"
WORKBENCH.model = Model("models/props_lab/huladoll.mdl")

function WORKBENCH:GetName()
    return marauth.language:Translate(self.name)
end

function WORKBENCH:GetDescription()
    return marauth.language:Translate(self.description)
end

function WORKBENCH:GetModel()
    return self.model
end

function WORKBENCH:CanPlayerUse(client)
    return true
end

function WORKBENCH:Register()
    assert(self.uniqueID != nil and self.uniqueID != "", "Workbench must have a unique ID")
    return marauth.crafting:RegisterWorkbench(self.uniqueID, self)
end

marauth.crafting.meta_workbench = WORKBENCH
