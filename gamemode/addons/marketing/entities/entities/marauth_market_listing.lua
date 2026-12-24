--- An item standing in the world for sale, or only on show when its item allows that (`canMarketDisplay`) and the seller chose it. It holds still: its physics is frozen, nothing can pick it up or push it, and players walk through it. Only what a buyer needs is networked (the item, how many, the price and its currency, and whether it is on show only); who is selling it and the rows it carries live in `marauth.marketing.listings` on the server alone.
---@class marauth_market_listing : ENT
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "#marauth.marketing.listing"
ENT.Author = "riggs9162"
ENT.Category = "Marauth"
ENT.Spawnable = false
ENT.AdminOnly = true

-- Model shown for an item that declares none.
local FALLBACK_MODEL = "models/props_junk/cardboard_box004a.mdl"

-- Icon beside the name on the look-at nameplate.
local NAMEPLATE_ICON = "marauth/icons/nameplates/coins.png"

--- Declares what the listing shows: the item class, how many are in the lot, the asking price with its currency, and whether it is on show only, which nobody can buy.
---@realm shared
function ENT:SetupDataTables()
    self:NetworkVar("String", 0, "ItemClass")
    self:NetworkVar("String", 1, "Currency")
    self:NetworkVar("Int", 0, "ItemCount")
    self:NetworkVar("Int", 1, "Price")
    self:NetworkVar("Bool", 0, "DisplayOnly")
end

--- The registered definition of the item for sale.
---@realm shared
---@return table|nil definition
function ENT:GetItemDefinition()
    return marauth.item:Get(self:GetItemClass())
end

--- What the listing is called in prompts and menus, such as `Cigarette x3`. The server hands out a phrase reference for a client to resolve; the client gets the text itself.
---@realm shared
---@return string name
function ENT:GetDisplayName()
    local definition, count = self:GetItemDefinition(), self:GetItemCount()
    if ( SERVER ) then return marauth.marketing:PackLot("marketing.lot", definition, count) end

    return marauth.marketing:GetLotText(definition, count)
end

if ( SERVER ) then
    --- Dresses the listing as a lot of `count` of an item before it is spawned, taking the model and skin from the item. The model is the one the item would lie in when dropped, through its `GetWorldModel` when it has one.
    ---@realm server
    ---@param definition table Item definition.
    ---@param count number Items in the lot.
    ---@param rowID? number First row of the lot.
    function ENT:SetItem(definition, count, rowID)
        local model = marauth.marketing:GetLotModel(definition, rowID) or FALLBACK_MODEL

        self:SetItemClass(definition.id)
        self:SetItemCount(count)
        self:SetModel(model)
        self:SetSkin(tonumber(definition.skin) or 0)
    end

    --- Gives the listing a frozen physics body that players pass through. A model without a physics mesh gets a box from its bounds instead, so the listing can still be aimed at and used.
    ---@realm server
    function ENT:Initialize()
        local model = self:GetModel()
        if ( !isstring(model) or model == "" ) then
            self:SetModel(FALLBACK_MODEL)
        end

        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetMoveType(MOVETYPE_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        self:SetUseType(SIMPLE_USE)

        local physics = self:GetPhysicsObject()
        if ( IsValid(physics) ) then
            physics:EnableMotion(false)
            physics:EnableGravity(false)
            physics:Sleep()
            return
        end

        local mins, maxs = marauth.marketing:GetBounds(self)
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_BBOX)
        self:SetCollisionBounds(mins, maxs)
    end

    --- A listing is used through the entity action menu, never through ordinary Use.
    ---@realm server
    function ENT:Use()
    end

    --- Hands the listing's record back when it disappears for any reason other than a sale, a theft or its seller taking it back.
    ---@realm server
    function ENT:OnRemove()
        marauth.marketing:OnListingRemoved(self)
    end
end

--- The physics gun never takes hold of a listing.
---@realm shared
---@return boolean bAllowed
function ENT:PhysgunPickup()
    return false
end

--- The gravity gun cannot carry a listing.
---@realm shared
---@return boolean bAllowed
function ENT:GravGunPickupAllowed()
    return false
end

--- The gravity gun cannot punt a listing.
---@realm shared
---@return boolean bAllowed
function ENT:GravGunPunt()
    return false
end

--- Only the remover works on a listing. Removing one takes it down and hands its items back to the seller.
---@realm shared
---@param client Player
---@param trace table
---@param mode string Tool mode.
---@return boolean bAllowed
function ENT:CanTool(client, trace, mode)
    return mode == "remover"
end

--- Only the remove property works on a listing, so it can never be made persistent or loosened.
---@realm shared
---@param client Player
---@param property string Property id.
---@return boolean bAllowed
function ENT:CanProperty(client, property)
    return property == "remove"
end

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.marketing.listing", "marketing.entity.name")

    --- Draws the item.
    ---@realm client
    function ENT:Draw()
        self:DrawModel()
    end

    --- Names the use prompt: the seller manages their own listing, everyone else buys it, or looks at it when it is on show only.
    ---@realm client
    ---@return string bind
    ---@return string phrase
    function ENT:GetUseText()
        if ( marauth.marketing:IsOwnListing(self) ) then return "+use", marauth.language:Get("marketing.use.manage") end

        return "+use", marauth.language:Get(self:GetDisplayOnly() and "marketing.use.look" or "marketing.use.purchase")
    end

    --- The look-at nameplate: what is for sale and what it costs, green when the viewer can afford it and red when they cannot, or that it is not for sale. The seller sees their own listing marked as theirs. Only someone looking straight at the listing sees it.
    ---@realm client
    ---@param client Player Local player looking at the listing.
    ---@return table nameplate Fields read by `marauth.nameplate`.
    function ENT:GetNameplate(client)
        local price = marauth.marketing:FormatPrice(self:GetPrice(), self:GetCurrency())
        local subtitle = marauth.language:Get("marketing.nameplate.sale", price)
        local subtitleColor = marauth.marketing:CanAfford(client, self) and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR

        if ( self:GetDisplayOnly() ) then
            subtitle = marauth.language:Get("marketing.nameplate.display")
            subtitleColor = MARAUTH_COLOR_GRAY_LIGHT
        end

        if ( marauth.marketing:IsOwnListing(self) ) then
            subtitle = self:GetDisplayOnly() and marauth.language:Get("marketing.nameplate.own_display") or marauth.language:Get("marketing.nameplate.own", price)
            subtitleColor = MARAUTH_COLOR_GRAY_LIGHT
        end

        return {
            name = self:GetDisplayName(),
            subtitle = subtitle,
            icon = marauth.ui:GetMaterial(NAMEPLATE_ICON),
            color = MARAUTH_COLOR_WHITE,
            subtitleColor = subtitleColor,
            position = marauth.nameplate:GetBoundsPosition(self),
        }
    end
end
