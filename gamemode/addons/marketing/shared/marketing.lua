--- Shared half of selling items: the price and currency rules, the placement test both realms run, the **Market** inventory action and the listing actions on the entity menu. The server half lives in `sv_marketing.lua`, the prompt and the preview in `cl_marketing.lua`.
---@realm shared

-- Lowest surface normal Z a listing may be set down on.
local MIN_SURFACE_NORMAL = 0.7

-- How far past the aimed point the sight trace runs, so it lands on the surface instead of stopping just short of it.
local SURFACE_PROBE = 4

-- How far (units) the sight trace may land from the aimed point and still count as reaching it.
local SIGHT_SLACK = 2

-- Share of the item's box the room test uses, so a listing may sit snugly against walls and other props.
local ROOM_SCALE = 0.85

-- Height the room test is lifted off the surface, so the surface itself never reads as an obstruction.
local ROOM_LIFT = 1

-- Gap left between the surface and the bottom of the item, so a flat bottom never flickers into the surface.
local SURFACE_LIFT = 0.25

--- Whether an entity is an item standing for sale.
---@realm shared
---@param entity Entity|nil Entity to test.
---@return boolean bListing
function marauth.marketing:IsListing(entity)
    return IsValid(entity) and entity:GetClass() == MARAUTH_MARKETING_LISTING_CLASS
end

--- Whether a player may confiscate a listing. Only contraband (`canConfiscate`) can be confiscated, and only by someone the schema allows through `CanPlayerConfiscateMarketItem`, which nobody passes unless a schema says so.
---@realm shared
---@param client Player Player who would confiscate it.
---@param listing Entity|nil Listing entity.
---@return boolean bAllowed
function marauth.marketing:CanConfiscate(client, listing)
    if ( !self:IsListing(listing) ) then return false end

    local definition = listing:GetItemDefinition()
    if ( !istable(definition) or definition.canConfiscate != true ) then return false end

    return hook.Run("CanPlayerConfiscateMarketItem", client, listing, definition) == true
end

--- Whether a seller may put an item on show without selling it: only items that set `canMarketDisplay`, such as a written page meant as a notice. Nobody can buy a listing on show, and it can still be stolen while its seller is away.
---@realm shared
---@param definition table|nil Item definition.
---@return boolean bDisplay
function marauth.marketing:CanDisplay(definition)
    return istable(definition) and definition.canMarketDisplay == true
end

--- The model a listing of an item stands as: the one the item would lie in when dropped, through its `GetWorldModel` when it has one, so the preview and the listing match the dropped item.
---@realm shared
---@param definition table Item definition.
---@param rowID? number First row of the lot.
---@return string|nil model
function marauth.marketing:GetLotModel(definition, rowID)
    local model = isfunction(definition.GetWorldModel) and definition:GetWorldModel(tonumber(rowID) or 0) or definition.model

    return isstring(model) and model != "" and model or nil
end

--- Whether a currency id names a registered currency.
---@realm shared
---@param currency any Currency id to test.
---@return boolean bCurrency
function marauth.marketing:IsCurrency(currency)
    return isstring(currency) and istable(marauth.currency.stored[currency])
end

--- Every registered currency id in a stable order, `default` first, for the price prompt and the change-currency action.
---@realm shared
---@return table currencies Currency ids.
function marauth.marketing:GetCurrencies()
    local currencies = {}

    for id in pairs(marauth.currency.stored) do
        if ( id != "default" ) then
            currencies[#currencies + 1] = id
        end
    end

    table.sort(currencies)

    if ( self:IsCurrency("default") ) then
        table.insert(currencies, 1, "default")
    end

    return currencies
end

--- A price as players read it, such as `25 credits`.
---@realm shared
---@param price number Amount asked.
---@param currency? string Currency id; anything unregistered reads as the default currency.
---@return string text
function marauth.marketing:FormatPrice(price, currency)
    return marauth.currency:Format(tonumber(price) or 0, false, self:IsCurrency(currency) and currency or "default")
end

--- A currency's name as a choice in a menu, such as `Credits`.
---@realm shared
---@param currency string Currency id.
---@return string label
function marauth.marketing:GetCurrencyLabel(currency)
    local data = marauth.currency.stored[currency] or marauth.currency.stored.default
    local name = marauth.language:Translate(tostring(istable(data) and ( data.plural or data.singular ) or currency))

    return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
end

--- Turns a requested price into the whole number a listing asks, inside `MARAUTH_CONFIG_MARKETING_PRICE_MIN` and `MARAUTH_CONFIG_MARKETING_PRICE_MAX`, or explains why it is refused. Fractions round down.
---@realm shared
---@param price any Requested price.
---@param currency? string Currency the price is in, for the wording of the refusal.
---@return number|nil price The accepted price.
---@return string|nil reason Refusal when the price is not accepted.
function marauth.marketing:ValidatePrice(price, currency)
    price = tonumber(price)

    local minimum = MARAUTH_CONFIG_MARKETING_PRICE_MIN
    local maximum = MARAUTH_CONFIG_MARKETING_PRICE_MAX

    if ( price != nil and price == price ) then
        price = math.floor(price)
    end

    if ( price == nil or price != price or price < minimum or price > maximum ) then
        return nil, marauth.language:Pack("marketing.price.range", self:FormatPrice(minimum, currency), self:FormatPrice(maximum, currency))
    end

    return price
end

--- The name a lot of `count` items reads as, such as `Cigarette x3`.
---@realm shared
---@param definition table|nil Item definition.
---@param count? number Items in the lot.
---@return string name
--- The item name a lot is made of, as its definition gives it: a phrase reference when the item's own name is one, or the phrase for an unknown item.
---@realm shared
---@param definition table|nil Item definition.
---@return string name
function marauth.marketing:GetItemName(definition)
    if ( !istable(definition) ) then return "@marketing.lot.unknown" end

    return isfunction(definition.GetName) and definition:GetName() or tostring(definition.name or definition.id)
end

--- The name a lot of `count` items reads as in English, such as `Cigarette x3`, for records that are kept rather than shown.
---@realm shared
---@param definition table|nil Item definition.
---@param count? number Items in the lot.
---@return string name
function marauth.marketing:GetLotName(definition, count)
    local name = marauth.language:TranslateFor(MARAUTH_LANGUAGE_DEFAULT, self:GetItemName(definition))

    count = tonumber(count) or 1
    if ( count > 1 ) then return name .. " x" .. count end

    return name
end

--- Packs a message that names a lot, under `<key>.one` for a single item and `<key>.other` for several: `{1}` is the item's name, `{2}` the count and the message's own values follow from `{3}`.
---@realm shared
---@param key string Phrase family key.
---@param definition table|nil Item definition of the lot.
---@param count number Items in the lot.
---@param ... any Values for `{3}` and on.
---@return string packed
function marauth.marketing:PackLot(key, definition, count, ...)
    count = tonumber(count) or 1

    return marauth.language:Pack(key .. ( count > 1 and ".other" or ".one" ), self:GetItemName(definition), count, ...)
end

--- The name a lot of `count` items reads as in the active language, such as `Cigarette x3`.
---@realm shared
---@param definition table|nil Item definition.
---@param count? number Items in the lot.
---@return string name
function marauth.marketing:GetLotText(definition, count)
    return marauth.language:Translate(self:PackLot("marketing.lot", definition, count))
end

--- Whether a backpack row is issued equipment, which belongs to the role it came with and is never sold. The server reads the row itself; the client reads the flag the inventory sync carries on issued rows.
---@realm shared
---@param inventory table Inventory holding the row.
---@param rowID number Row id.
---@return boolean bIssued
function marauth.marketing:IsIssuedRow(inventory, rowID)
    if ( SERVER ) then return marauth.item.row:GetData(rowID).bIssued == true end

    local entry = inventory:GetItem(rowID)

    return istable(entry) and istable(entry.data) and entry.data.bIssued == true
end

--- The rows of a backpack stack a lot may be made of, in the order it takes them: the chosen row, then the rest of its stack (same item, same cell) in id order. Issued rows are left out, so a stack that mixes issued and other copies only sells the others.
---@realm shared
---@param inventory table Inventory holding the stack.
---@param rowID any Row the player chose.
---@return table rows Row ids that may be sold.
---@return number issued Rows of the stack left out because they are issued.
function marauth.marketing:GetSellableRows(inventory, rowID)
    local rows = {}
    local issued = 0

    rowID = tonumber(rowID)

    local entry = rowID and inventory:GetItem(rowID)
    if ( !istable(entry) ) then return rows, issued end

    local bChosen = false

    for id, other in inventory:Iter_ByClass(entry.class) do
        if ( other.x != entry.x or other.y != entry.y ) then continue end

        if ( self:IsIssuedRow(inventory, id) ) then
            issued = issued + 1
        elseif ( id == rowID ) then
            bChosen = true
        else
            rows[#rows + 1] = id
        end
    end

    table.sort(rows)

    if ( bChosen ) then
        table.insert(rows, 1, rowID)
    end

    return rows, issued
end

--- Whether a listing may rest on an entity. Never on a person, a vehicle, another listing or a dropped item, since any of them could move away and leave it standing on nothing.
---@realm shared
---@param entity Entity|nil Entity under the aimed point; the world is always fine.
---@return boolean bAllowed
function marauth.marketing:CanRestOn(entity)
    if ( !IsValid(entity) ) then return true end
    if ( entity:IsPlayer() or entity:IsNPC() or entity:IsNextBot() or entity:IsVehicle() ) then return false end

    local class = entity:GetClass()

    return class != MARAUTH_MARKETING_LISTING_CLASS and class != "marauth_base_item"
end

--- Where a listing stands when its item is set down at `contact` facing `yaw`: the model's box is centred over the point, with its bottom on the surface.
---@realm shared
---@param contact Vector Point on the surface.
---@param yaw number Facing in degrees.
---@param mins Vector Model bounds minimum.
---@param maxs Vector Model bounds maximum.
---@return Vector position Origin of the listing.
---@return Angle angles Angles of the listing.
function marauth.marketing:GetPlacement(contact, yaw, mins, maxs)
    local angles = Angle(0, math.NormalizeAngle(yaw), 0)
    local footprint = Vector(( mins.x + maxs.x ) * 0.5, ( mins.y + maxs.y ) * 0.5, mins.z)
    footprint:Rotate(angles)

    return contact - footprint + Vector(0, 0, SURFACE_LIFT), angles
end

--- Whether the item's box fits where the listing would stand. People never count, since a listing does not collide with them, and neither does the preview or listing itself.
---@realm shared
---@param position Vector Origin of the listing.
---@param angles Angle Angles of the listing.
---@param mins Vector Model bounds minimum.
---@param maxs Vector Model bounds maximum.
---@param ignore? Entity Preview or listing entity left out of the test.
---@return boolean bRoom
function marauth.marketing:HasRoom(position, angles, mins, maxs, ignore)
    local half = ( maxs - mins ) * 0.5
    local radians = math.rad(angles.y)
    local cosine, sine = math.abs(math.cos(radians)), math.abs(math.sin(radians))
    local extent = Vector(cosine * half.x + sine * half.y, sine * half.x + cosine * half.y, half.z) * ROOM_SCALE
    local center = LocalToWorld(( mins + maxs ) * 0.5, angle_zero, position, angles) + Vector(0, 0, ROOM_LIFT)

    local trace = util.TraceHull({
        start = center,
        endpos = center,
        mins = -extent,
        maxs = extent,
        mask = MASK_SOLID,
        filter = function(entity)
            return entity != ignore and !entity:IsPlayer() and !entity:IsNPC() and !entity:IsNextBot()
        end,
    })

    return !trace.Hit and !trace.StartSolid
end

--- Whether a listing may be set down at the point a player aimed at, explaining the first thing that stops it. The point must be within `MARAUTH_CONFIG_MARKETING_PLACE_DISTANCE` of the player's eyes and in their sight, on something flat that cannot move away, with room for the item. Both realms run it: the client to colour the preview, the server again before anything is placed.
---@realm shared
---@param client Player Player setting it down.
---@param contact Vector Point the player aimed at.
---@param position Vector Origin the listing would take, from `GetPlacement`.
---@param angles Angle Angles the listing would take.
---@param mins Vector Model bounds minimum.
---@param maxs Vector Model bounds maximum.
---@param ignore? Entity Preview or listing entity left out of every test.
---@return boolean bValid
---@return string|nil reason Why the spot is refused.
function marauth.marketing:CheckPlacement(client, contact, position, angles, mins, maxs, ignore)
    local eyes = client:GetShootPos()
    local reach = MARAUTH_CONFIG_MARKETING_PLACE_DISTANCE
    if ( eyes:DistToSqr(contact) > reach * reach ) then return false, "@marketing.place.far" end

    local direction = contact - eyes
    direction:Normalize()

    local sight = util.TraceLine({
        start = eyes,
        endpos = contact + direction * SURFACE_PROBE,
        filter = { client, ignore },
        mask = MASK_SOLID,
    })

    if ( !sight.Hit or sight.HitSky or sight.HitPos:DistToSqr(contact) > SIGHT_SLACK * SIGHT_SLACK ) then return false, "@marketing.place.sight" end
    if ( sight.HitNormal.z < MIN_SURFACE_NORMAL ) then return false, "@marketing.place.flat" end
    if ( !self:CanRestOn(sight.Entity) ) then return false, "@marketing.place.blocked" end
    if ( !self:HasRoom(position, angles, mins, maxs, ignore) ) then return false, "@marketing.place.room" end

    return true
end

--- The bounds a listing is placed by. Both realms read the model's own box, so the preview and the listing the server spawns stand in exactly the same place; a model without a usable box falls back to the entity's collision bounds.
---@realm shared
---@param entity Entity Preview or listing entity carrying the model.
---@return Vector mins
---@return Vector maxs
function marauth.marketing:GetBounds(entity)
    local mins, maxs = entity:GetModelBounds()
    if ( !isvector(mins) or !isvector(maxs) or ( maxs - mins ):LengthSqr() < 1 ) then
        mins, maxs = entity:OBBMins(), entity:OBBMaxs()
    end

    return mins, maxs
end

--- The inventory action every item inherits through `base_item`. It is offered on backpack rows of anything that may leave its owner, as long as the stack holds a copy that was not issued; the server checks every row again when the lot is placed.
local MARKET_ACTION = {
    name = MARAUTH_MARKETING_ACTION,
    label = "@marketing.action.market",
    order = 45,
    OnCanRun = function(item, origin, context)
        if ( !istable(origin) or origin.kind != "backpack" or item.permanent or item.soulBound ) then return false end

        local inventory = marauth.client:GetInventory()

        return istable(inventory) and #marauth.marketing:GetSellableRows(inventory, context.rowID) > 0
    end,
    OnRun = function(item, origin, context)
        marauth.marketing:OpenPrompt(item, context.rowID)
    end,
}

--- Adds **Market** to `base_item`, so every item that derives from it offers the action. Replaces an earlier copy, so a Lua refresh never stacks duplicates, and runs again whenever `base_item` is registered anew.
---@realm shared
function marauth.marketing:InstallItemAction()
    local base = marauth.item.stored.base_item
    if ( !istable(base) ) then return end

    local actions = rawget(base, "actions")
    if ( !istable(actions) ) then
        actions = {}
        base.actions = actions
    end

    for i = 1, #actions do
        if ( actions[i].name == MARKET_ACTION.name ) then
            actions[i] = MARKET_ACTION
            return
        end
    end

    actions[#actions + 1] = MARKET_ACTION
end

--- Registers the listing actions on the entity menu: buyers get **Purchase** and **Steal**, the seller **Take off sale**, **Change price** and, with more than one currency registered, **Change currency**, and anyone may inspect the condition of something that wears. A listing on show only offers no Purchase and no price or currency changes. The menu itself checks reach and characters; each action checks the rest when it runs, so a refusal can say why. `entity_menu` loads before this addon, so the actions register straight away, and `OnSchemaLoaded` registers them again in case the menu only arrives with the schema.
---@realm shared
function marauth.marketing:RegisterActions()
    local menu = marauth.entityMenu
    if ( !istable(menu) or !isfunction(menu.RegisterAction) ) then return end

    local function isBuyer(client, target)
        return self:IsListing(target) and !self:IsSeller(client, target)
    end

    local function isSeller(client, target)
        return self:IsListing(target) and self:IsSeller(client, target)
    end

    local function isPricedSeller(client, target)
        return isSeller(client, target) and !target:GetDisplayOnly()
    end

    menu:RegisterAction("marketing.purchase", {
        Label = function(_, target)
            return marauth.language:Pack("marketing.purchase.label", self:FormatPrice(target:GetPrice(), target:GetCurrency()))
        end,
        description = "@marketing.purchase.description",
        order = 10,
        Supports = function(client, target)
            return isBuyer(client, target) and !target:GetDisplayOnly()
        end,
        CanRun = function(_, _, input)
            return input == nil or istable(input)
        end,
        GetData = function(_, target)
            return { price = target:GetPrice(), currency = target:GetCurrency() }
        end,
        BuildInput = function(panel, choice)
            panel:Submit(choice.id, choice.data)
        end,
        OnRun = function(client, target, input, context)
            local bBought, message = self:Purchase(client, target, input)
            menu:Result(client, bBought and "@marketing.result.purchased" or "@marketing.result.purchase_failed", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.steal", {
        Label = "@marketing.steal.label",
        description = "@marketing.steal.description",
        order = 20,
        Supports = isBuyer,
        CanRun = function()
            return true
        end,
        OnRun = function(client, target, _, context)
            local bStolen, message = self:Steal(client, target)
            menu:Result(client, bStolen and "@marketing.result.stolen" or "@marketing.result.steal_failed", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.confiscate", {
        Label = "@marketing.confiscate.label",
        description = "@marketing.confiscate.description",
        order = 15,
        Supports = function(client, target)
            return isBuyer(client, target) and self:CanConfiscate(client, target)
        end,
        CanRun = function()
            return true
        end,
        OnRun = function(client, target, _, context)
            local bConfiscated, message = self:Confiscate(client, target)
            menu:Result(client, bConfiscated and "@marketing.result.confiscated" or "@marketing.result.confiscate_failed", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.withdraw", {
        Label = "@marketing.withdraw.label",
        description = "@marketing.withdraw.description",
        order = 10,
        Supports = isSeller,
        CanRun = function()
            return true
        end,
        OnRun = function(client, target, _, context)
            local bWithdrawn, message = self:Withdraw(client, target)
            menu:Result(client, bWithdrawn and "@marketing.result.taken_off_sale" or "@marketing.result.take_back_failed", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.price", {
        Label = "@marketing.price.change",
        description = "@marketing.price.description",
        order = 20,
        Supports = isPricedSeller,
        CanRun = function(_, target, input)
            return input == nil or self:ValidatePrice(input, target:GetCurrency()) != nil
        end,
        GetData = function(_, target)
            return { price = target:GetPrice(), currency = target:GetCurrency() }
        end,
        BuildInput = function(panel, choice)
            self:ShowPriceInput(panel, choice)
        end,
        OnRun = function(client, target, input, context)
            local bChanged, message = self:SetPrice(client, target, input)
            menu:Result(client, bChanged and "@marketing.result.price_changed" or "@marketing.result.price_unchanged", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.currency", {
        Label = "@marketing.currency.label",
        description = "@marketing.currency.description",
        order = 30,
        Supports = function(client, target)
            return isPricedSeller(client, target) and #self:GetCurrencies() > 1
        end,
        CanRun = function(_, target, input)
            return input == nil or ( self:IsCurrency(input) and input != target:GetCurrency() )
        end,
        GetData = function(_, target)
            local choices = {}

            for _, currency in ipairs(self:GetCurrencies()) do
                if ( currency != target:GetCurrency() ) then
                    choices[#choices + 1] = { id = currency, label = self:GetCurrencyLabel(currency) }
                end
            end

            return choices
        end,
        BuildInput = function(panel, choice)
            panel:ShowChoices(choice, marauth.language:Get("marketing.currency.ask"))
        end,
        OnRun = function(client, target, input, context)
            local bChanged, message = self:SetCurrency(client, target, input)
            menu:Result(client, bChanged and "@marketing.result.currency_changed" or "@marketing.result.currency_unchanged", message, context.token)
        end,
    })

    menu:RegisterAction("marketing.condition", {
        Label = "@marketing.condition.label",
        description = "@marketing.condition.description",
        order = 40,
        Supports = function(_, target)
            return self:IsListing(target)
        end,
        CanRun = function(_, target)
            return marauth.durability != nil and marauth.durability:IsTracked(target:GetItemDefinition())
        end,
        OnRun = function(client, target, _, context)
            menu:Result(client, "@marketing.result.condition", self:DescribeCondition(target), context.token)
        end,
    })
end

marauth.marketing:InstallItemAction()
marauth.marketing:RegisterActions()
