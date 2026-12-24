AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

-- Fallback model used until SetItem applies the definition's model. Keeps the entity from spawning as an empty error model when the class is assigned a tick or two after Initialize runs.
local FALLBACK_MODEL = "models/props_junk/cardboard_box004a.mdl"

--- Sets up the dropped-item prop with the fallback model and VPHYSICS body until SetItem applies the real definition.
---@realm server
function ENT:Initialize()
    self:SetModel(FALLBACK_MODEL)
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    self:SetCustomCollisionCheck(true)

    local phys = self:GetPhysicsObject()
    if ( IsValid(phys) ) then
        phys:Wake()
    end
end

--- The part of a drop's row data every client may see: its condition and the keys its item lists in `networkedData`, the same scalars the inventory sync sends. Everything else, such as what a note says, stays on the server.
---@param definition table|nil Item definition.
---@param extra table|nil Per-instance extras.
---@return table|nil public
local function PublicExtras(definition, extra)
    if ( !istable(extra) ) then return nil end

    local keys = istable(definition) and istable(definition.networkedData) and definition.networkedData or {}
    local public = {}

    for key, value in pairs(extra) do
        if ( key != MARAUTH_DATA_DURABILITY and !keys[key] ) then continue end

        if ( isstring(value) and #value <= 256 or isbool(value) or isnumber(value) and value == value and math.abs(value) < math.huge ) then
            public[key] = value
        end
    end

    return next(public) and public or nil
end

--- Stores the stack's row identities and individual data on the server, replicating its quantity, its first row and the public part of that row's data for world prompts.
---@realm server
---@param class string Item registry id.
---@param rowID number marauth_items.id this drop carries.
---@param extra table|nil Per-instance extras (mirror of marauth_items.data).
---@param rows? table[] Stack entries with an id and per-instance data; omitted for a single item.
function ENT:SetItem(class, rowID, extra, rows)
    local definition = marauth.item:Get(class)

    self.itemRows = istable(rows) and table.Copy(rows) or {
        {id = tonumber(rowID) or 0, data = table.Copy(extra or {})},
    }

    self.itemExtras = istable(extra) and extra or nil

    self:SetSyncVar("class", tostring(class or ""))
    self:SetSyncVar("rowID", tonumber(rowID) or 0)
    self:SetSyncVar("extra", PublicExtras(definition, extra))
    self:SetSyncVar("count", #self.itemRows)

    if ( !istable(definition) ) then return end

    local model = isfunction(definition.GetWorldModel) and definition:GetWorldModel(tonumber(rowID) or 0, extra) or definition.model
    model = isstring(model) and model or ""
    if ( model == "" ) then return end

    self:SetModel(model)
    self:SetSkin(tonumber(definition.skin) or 0)

    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    self:SetCustomCollisionCheck(true)

    local phys = self:GetPhysicsObject()
    if ( IsValid(phys) ) then
        phys:Wake()
    end
end

--- Returns each carried row and its fallback data, including drops created before stack support was loaded.
---@realm server
---@return table[] rows Stack entries with an id and per-instance data.
function ENT:GetItemRows()
    return self.itemRows or {
        {id = self:GetRowID(), data = self:GetExtras() or {}},
    }
end

--- Hands the complete drop to the item library for atomic pickup.
---@realm server
---@param activator Player Player using the entity.
---@param caller Entity Entity that triggered the use.
function ENT:Use(activator, caller)
    if ( marauth.entityMenu and marauth.entityMenu:Supports(activator, self) ) then return end

    marauth.item.world:PickUp(self, activator)
end
