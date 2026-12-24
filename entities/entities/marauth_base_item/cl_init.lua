include("shared.lua")

local CATEGORY_ICONS = {
    [MARAUTH_ITEM_WEAPON] = "marauth/icons/rifle.png",
    [MARAUTH_ITEM_AMMUNITION] = "marauth/icons/nameplates/ammo-box.png",
    [MARAUTH_ITEM_ARMOR] = "marauth/icons/shield.png",
    [MARAUTH_ITEM_APPAREL] = "marauth/icons/t-shirt.png",
    [MARAUTH_ITEM_GEAR] = "marauth/icons/backpack.png",
    [MARAUTH_ITEM_MEDICAL] = "marauth/icons/medicine-symbol.png",
    [MARAUTH_ITEM_PROVISION] = "marauth/icons/nameplates/meal.png",
    [MARAUTH_ITEM_MATERIAL] = "marauth/icons/nameplates/metal-bar.png",
    [MARAUTH_ITEM_SALVAGE] = "marauth/icons/settings.png",
    [MARAUTH_ITEM_SUPPLY] = "marauth/icons/nameplates/cardboard-box.png",
    [MARAUTH_ITEM_DOCUMENT] = "marauth/icons/nameplates/papers.png",
    [MARAUTH_ITEM_CURRENCY] = "marauth/icons/nameplates/coins.png",
    [MARAUTH_ITEM_DEPLOYABLE] = "marauth/icons/box.png",
}

--- Presents the drop's replicated quantity and condition without consulting private inventory rows.
---@realm client
---@param client Player
---@return table
function ENT:GetNameplate(client)
    local definition = self:GetItemDefinition()
    local category = definition and definition.category
    local subtitle = marauth.item:GetCategoryLabel(category)
    local extras = self:GetExtras()
    local condition = extras and tonumber(extras[MARAUTH_DATA_DURABILITY])

    if ( definition and condition and marauth.durability:IsTracked(definition) ) then
        local fraction = math.Clamp(condition / marauth.durability:GetMax(definition), 0, 1)

        subtitle = fraction <= 0 and marauth.language:Get("entities.item.broken") or marauth.language:Get("entities.item.condition", math.Round(fraction * 100))
    end

    return {
        name = self:GetDisplayName(),
        subtitle = subtitle,
        icon = marauth.ui:GetMaterial(CATEGORY_ICONS[category] or CATEGORY_ICONS[MARAUTH_ITEM_SUPPLY]),
        color = MARAUTH_COLOR_WHITE,
        subtitleColor = MARAUTH_COLOR_GRAY_LIGHT,
        position = marauth.nameplate:GetBoundsPosition(self),
    }
end

--- Renders the dropped-item prop using its current model, drawn in the material its definition's `GetModelMaterial` picks for this drop's public data, when it picks one.
---@realm client
function ENT:Draw()
    local definition = self:GetItemDefinition()
    local material = istable(definition) and isfunction(definition.GetModelMaterial) and definition:GetModelMaterial({ data = self:GetExtras() }) or nil

    if ( !material ) then
        self:DrawModel()
        return
    end

    render.MaterialOverride(material)
    self:DrawModel()
    render.MaterialOverride()
end
