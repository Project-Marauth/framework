ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "#marauth.crafting.resource_node"
ENT.Category = "Marauth"
ENT.Spawnable = false

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.crafting.resource_node", "crafting.entity.resource_node")
end

--- Resolves the registered resource definition displayed and harvested by this node.
---@return table|nil
function ENT:GetResourceDefinition()
    return marauth.gathering.types[self.resourceType or self:GetSyncVar("gathering.type")]
end

if ( SERVER ) then
    --- Initializes a fixed resource node from its registered type.
    function ENT:Initialize()
        local definition = self:GetResourceDefinition()
        if ( !definition or !isstring(definition.model) or !util.IsValidModel(definition.model) or definition.model == "models/error.mdl" ) then
            marauth.util:PrintWarning("Resource node requires a valid registered type and model: " .. tostring(self.resourceType))
            self:Remove()
            return
        end

        self:SetSyncVar("gathering.type", definition.id)
        self:SetModel(definition.model)
        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetUseType(SIMPLE_USE)
    end

    --- Starts a tool-bound gathering interaction.
    ---@param client Player
    function ENT:Use(client)
        marauth.gathering:Harvest(client, self)
    end
else
    --- Draws the configured resource model.
    function ENT:Draw()
        self:DrawModel()
    end
end
