AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    local model = self:GetModel()
    if ( !isstring(model) or model == "" or model == "models/error.mdl" ) then
        self:SetModel("models/props_junk/wood_crate002a.mdl")
    end

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)

    self:SetUseType(SIMPLE_USE)

    local physicsObject = self:GetPhysicsObject()
    if ( IsValid(physicsObject) ) then
        physicsObject:EnableMotion(false)
        physicsObject:Sleep()
    end

    timer.Simple(0, function()
        if ( !IsValid(self) ) then return end

        marauth.lootable:SetupEntity(self)
    end)
end

--- Hands the whole search / force-open flow to `marauth.lootable`, which owns gating, the interaction dial, rolling, refills, and the storage session the loot is taken through. Faction rules belong to the type's `factions` list or the `CanPlayerSearchLootable` hook, not to the entity, so a schema without HL2RP's factions can use it.
---@realm server
---@param activator Player
function ENT:Use(activator)
    if ( !marauth.util:IsValidPlayer(activator) ) then return end

    marauth.lootable:BeginUse(activator, self)
end
