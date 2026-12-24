ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "#marauth.crafting.station"
ENT.Category = "Marauth"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.stationID = "crafting"
ENT.bCraftingStation = true

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.crafting.station", "crafting.entity.station")
end

--- Returns the registered workstation group assigned to this entity, following retired station IDs to their replacement.
---@return string id
function ENT:GetWorkbenchID()
    return marauth.crafting:ResolveWorkbenchID(self:GetSyncVar("crafting.stationID", self.stationID))
end

if ( SERVER ) then
    --- Creates a solid, immobile station using its registered model. A workbench may declare `scale` to draw its model larger or smaller; the collision mesh is the model's own, so keep the factor close to one.
    function ENT:Initialize()
        local definition = marauth.crafting:GetWorkbench(self.stationID) or {}
        self:SetModel(definition.model or "models/props_combine/combine_interface001.mdl")

        if ( isnumber(definition.scale) and definition.scale > 0 and definition.scale != 1 ) then
            self:SetModelScale(definition.scale, 0)
        end

        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetMoveType(MOVETYPE_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetUseType(SIMPLE_USE)
        self:SetSyncVar("crafting.stationID", self.stationID)
        local physics = self:GetPhysicsObject()
        if ( IsValid(physics) ) then
            physics:EnableMotion(false)
        end
    end

    --- Opens the owner's character crafting workspace after server validation.
    function ENT:Use(client)
        marauth.crafting:Open(client, self)
    end
end
