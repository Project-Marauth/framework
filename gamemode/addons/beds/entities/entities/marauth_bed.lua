--- Invisible rest spot placed over any prop in the World Editor. It is deliberately not solid: `marauth.beds` tests its box against the player's aim itself, so nothing in the world can bump into, shoot or trace against it. The cube model exists only so the engine transmits the entity; it is never drawn.
---@class marauth_bed : ENT
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Bed"
ENT.Author = "riggs9162"
ENT.Category = "Marauth"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl"

--- Declares the authored hitbox, the World Editor's preview choice, and whoever is resting here.
---@realm shared
function ENT:SetupDataTables()
    self:NetworkVar("Vector", 0, "HitboxMins")
    self:NetworkVar("Vector", 1, "HitboxMaxs")
    self:NetworkVar("Int", 0, "Preview")
    self:NetworkVar("Entity", 0, "Occupant")
end

--- Joins the realm's bed list and, on the server, sets the entity up as a non-solid marker with the default hitbox. The World Editor restores any authored values after this.
---@realm shared
function ENT:Initialize()
    marauth.beds.entities[self] = true

    if ( CLIENT ) then
        self:SetRenderBounds(Vector(-64, -64, -16), Vector(64, 64, 64))
        return
    end

    self:SetModel(self.Model)
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)
    self:SetHitboxMins(MARAUTH_BED_HITBOX_MINS)
    self:SetHitboxMaxs(MARAUTH_BED_HITBOX_MAXS)
    self:SetPreview(1)
end

if ( CLIENT ) then
    --- The bed itself is invisible.
    ---@realm client
    function ENT:Draw()
    end

    --- Draws the preview body for builders.
    ---@realm client
    function ENT:DrawTranslucent()
        marauth.beds:DrawGhost(self)
    end

    --- Names the use prompt.
    ---@realm client
    ---@return string bind
    ---@return string phrase
    function ENT:GetUseText()
        return "+use", marauth.language:Get("beds.use.rest")
    end
end
