AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

--- Configures the entity's model, physics, and idle animation on spawn.
---@realm server
function ENT:Initialize()
    self:SetModel(self.DefaultModel)
    self:SetUseType(SIMPLE_USE)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_VPHYSICS)
    self:DrawShadow(true)
    self:SetCollisionGroup(COLLISION_GROUP_NONE)

    self:ResetSequence(self:LookupSequence("idle_all_01"))
    self:SetPlaybackRate(1)

    local phys = self:GetPhysicsObject()
    if ( IsValid(phys) ) then
        phys:EnableMotion(false)
        phys:Sleep()
    end
end

--- Periodic server think; keeps the entity ticking for frame advancement.
---@realm server
---@return boolean
function ENT:Think()
    self:NextThink(CurTime() + 0.2)
    return true
end

--- Routes a player +use interaction to the NPC subsystem's use handler.
---@realm server
---@param activator Entity Entity that triggered the use; ignored unless it is a player.
---@param caller Entity Entity that initiated the use call.
function ENT:Use(activator, caller)
    if ( !IsValid(activator) or !activator:IsPlayer() ) then return end

    marauth.npc:HandleUse(activator, self)
end

--- Binds this physical entity to a registration record. Applies the resolved model immediately so the world appearance matches the registration.
---@realm server
---@param id string Registration id, previously passed to `marauth.npc:Register`.
function ENT:SetNpcId(id)
    if ( !isstring(id) ) then return end

    self:SetSyncVar("npcId", id)

    local record = marauth.npc:Get(id)
    if ( !istable(record) ) then return end

    if ( isstring(record.defKey) and record.defKey != "" ) then
        self:SetSyncVar("npcDef", record.defKey)
    end

    if ( marauth.builder and marauth.builder.EncodeValue ) then
        local projection = marauth.builder:EncodeValue(record)
        projection.pos = nil
        projection.ang = nil

        projection.icon = marauth.npc:GetIconPath(record.icon)

        self:SetSyncVar("npcRecord", projection)
    end

    local modelPath = marauth.npc:GetDisplayModel(record)
    if ( isstring(modelPath) and modelPath != "" ) then
        self:SetModel(modelPath)
    end

    if ( marauth.builder and marauth.builder.ApplyAppearance ) then
        marauth.builder:ApplyAppearance(self, {
            skin         = record.skin,
            bodygroups   = record.bodygroups,
            submaterials = record.submaterials,
            material     = record.material,
            scale        = record.scale,
        })
    end
end
