--- Invisible loot container placed over any cabinet in the World Editor. It is deliberately not solid: `marauth.lootVolumes` tests its box against the player's aim itself, so the cabinet underneath keeps every bullet and tool. The cube model exists only so the engine transmits the entity; it is never drawn. Its loot profile rides the data table so the World Editor saves and restores it with the hitbox.
---@class marauth_loot_volume : ENT
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Loot Volume"
ENT.Author = "riggs9162"
ENT.Category = "Marauth"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT
ENT.Model = "models/hunter/blocks/cube025x025x025.mdl"

--- Declares the authored hitbox and the loot profile id.
---@realm shared
function ENT:SetupDataTables()
    self:NetworkVar("Vector", 0, "HitboxMins")
    self:NetworkVar("Vector", 1, "HitboxMaxs")
    self:NetworkVar("String", 0, "LootType")

    if ( SERVER ) then
        self:NetworkVarNotify("LootType", self.OnLootTypeChanged)
    end
end

--- Joins the realm's volume list and, on the server, sets the entity up as a non-solid marker with the default hitbox. The World Editor restores any authored values after this, and the profile is applied as it arrives.
---@realm shared
function ENT:Initialize()
    marauth.lootVolumes.entities[self] = true

    if ( CLIENT ) then
        self:SetRenderBounds(Vector(-64, -64, -16), Vector(64, 64, 64))
        return
    end

    self:SetModel(self.Model)
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)
    self:SetHitboxMins(MARAUTH_LOOT_VOLUME_HITBOX_MINS)
    self:SetHitboxMaxs(MARAUTH_LOOT_VOLUME_HITBOX_MAXS)
    self:ApplyLootType()
end

if ( SERVER ) then
    --- Re-registers the volume with the loot service when its profile changes.
    ---@realm server
    function ENT:OnLootTypeChanged(_, old, new)
        if ( old == new ) then return end

        timer.Simple(0, function()
            if ( IsValid(self) ) then self:ApplyLootType() end
        end)
    end

    --- Points the loot service at the profile named in the data table. The service caches the resolved type on `lootTypeID`, so that is cleared first; a volume with no profile stays inert.
    ---@realm server
    function ENT:ApplyLootType()
        local lootType = self:GetLootType()
        if ( !isstring(lootType) or lootType == "" ) then return end
        if ( self.lootTypeID == lootType and isstring(self.lootableKey) ) then return end

        self.lootTypeID = nil
        self.lootType = lootType
        marauth.lootable:SetupEntity(self)
    end
end

if ( CLIENT ) then
    local BOX_COLOR = Color(200, 160, 60)

    --- The volume itself is invisible.
    ---@realm client
    function ENT:Draw()
    end

    --- Draws the hitbox for builders. Everyone else sees nothing at all.
    ---@realm client
    function ENT:DrawTranslucent()
        local builder = marauth.builder
        if ( !builder or !builder:IsBuilding(marauth.client) ) then return end

        render.DrawWireframeBox(self:GetPos(), self:GetAngles(), self:GetHitboxMins(), self:GetHitboxMaxs(), BOX_COLOR, true)
    end

    --- Names the use prompt from the loot service's locked flag, as a model-backed container does.
    ---@realm client
    ---@return string bind
    ---@return string phrase
    function ENT:GetUseText()
        if ( self:GetLootType() == "" ) then return end

        if ( self:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false) ) then
            return "+use", marauth.language:Get("lootvolumes.use.forceopen")
        end

        return "+use", marauth.language:Get("lootvolumes.use.search")
    end

    --- Look-at nameplate mirroring the registered loot type through NW2, with the locked or searched state as the subtitle.
    ---@realm client
    ---@return table
    function ENT:GetNameplate()
        local name = marauth.language:Translate(self:GetNW2String(MARAUTH_LOOTABLE_NW_NAME, ""))
        if ( name == "" ) then
            name = marauth.language:Get("lootvolumes.name.default")
        end

        local subtitle = marauth.language:Get("lootvolumes.subtitle.lootable")
        local requirement = marauth.lootable:GetRequirementText(self, LocalPlayer())
        if ( self:GetLootType() == "" ) then
            subtitle = marauth.language:Get("lootvolumes.subtitle.noprofile")
        elseif ( requirement ) then
            subtitle = marauth.language:Translate(requirement)
        elseif ( self:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false) ) then
            subtitle = marauth.language:Get("lootvolumes.subtitle.locked")
        elseif ( self:GetNW2Int(MARAUTH_LOOTABLE_NW_NEXT_REFILL, 0) > os.time() ) then
            subtitle = marauth.language:Get("lootvolumes.subtitle.searched")
        end

        return {
            name = name,
            subtitle = subtitle,
            icon = MARAUTH_MATERIAL_ICON_BOX,
            color = MARAUTH_COLOR_WHITE,
            subtitleColor = MARAUTH_COLOR_GRAY_LIGHT,
        }
    end
end
