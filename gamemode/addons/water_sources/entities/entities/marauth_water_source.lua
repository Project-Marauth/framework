--- Invisible water source placed over a sink or tap in the World Editor. It is deliberately not solid: `marauth.waterSources` tests its box against the player's aim itself, so nothing in the world can bump into, shoot or trace against it. The cube model exists only so the engine transmits the entity; it is never drawn.
---@class marauth_water_source : ENT
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Water Source"
ENT.Author = "riggs9162"
ENT.Category = "Marauth"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl"

--- Declares the authored hitbox and whether the water is clean.
---@realm shared
function ENT:SetupDataTables()
    self:NetworkVar("Vector", 0, "HitboxMins")
    self:NetworkVar("Vector", 1, "HitboxMaxs")
    self:NetworkVar("Bool", 0, "Clean")
end

--- Joins the realm's source list and, on the server, sets the entity up as a non-solid marker with the default hitbox. The World Editor restores any authored values after this.
---@realm shared
function ENT:Initialize()
    marauth.waterSources.entities[self] = true

    if ( CLIENT ) then
        self:SetRenderBounds(Vector(-64, -64, -16), Vector(64, 64, 64))
        return
    end

    self:SetModel(self.Model)
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)
    self:SetHitboxMins(MARAUTH_WATER_HITBOX_MINS)
    self:SetHitboxMaxs(MARAUTH_WATER_HITBOX_MAXS)
    self:SetClean(false)
end

if ( CLIENT ) then
    local BOX_COLOR_DIRTY = Color(140, 120, 60)
    local BOX_COLOR_CLEAN = Color(80, 160, 220)

    --- The source itself is invisible.
    ---@realm client
    function ENT:Draw()
    end

    --- Draws the hitbox for builders. Everyone else sees nothing at all.
    ---@realm client
    function ENT:DrawTranslucent()
        local builder = marauth.builder
        if ( !builder or !builder:IsBuilding(marauth.client) ) then return end

        render.DrawWireframeBox(self:GetPos(), self:GetAngles(), self:GetHitboxMins(), self:GetHitboxMaxs(), self:GetClean() and BOX_COLOR_CLEAN or BOX_COLOR_DIRTY, true)
    end

    --- Names the use prompt.
    ---@realm client
    ---@return string bind
    ---@return string phrase
    function ENT:GetUseText()
        return "+use", self:GetClean() and marauth.language:Get("watersources.use.drink") or marauth.language:Get("watersources.use.drinkdirty")
    end
end
