---@class marauth.marketing
--- Server half of selling items: every listing standing in the world, putting one up from the backpack, buying, stealing and taking one back, and taking a seller's listings down when they leave play. A listed row leaves the seller's backpack grid but its `invID` still names the seller's inventory, so the database goes on counting it as theirs: if the server stops, or a listing is lost before it is settled, the inventory's own orphan recovery hands the row back the next time that inventory loads. A sale or a theft moves the rows into the taker's inventory, and a sale moves the price between the money the two characters carry, all inside one server tick. Nothing networked about a listing names its seller.
---@realm server
---@field listings table<Entity, table> Every listing standing in the world, keyed by its entity: `{ character, characterID, inventoryID, class, rows, price, currency, bDisplay }`. `bDisplay` marks a listing on show only, which nobody can buy.
---@field stealCooldowns table<string, number> Thief SteamID64 to the `CurTime()` before which they may not list anything.

marauth.marketing.listings = marauth.marketing.listings or {}
marauth.marketing.stealCooldowns = marauth.marketing.stealCooldowns or {}

--- Whether a value is a real, finite number, the only kind a client could honestly have sent.
---@param value any
---@return boolean bFinite
local function isFinite(value)
    return isnumber(value) and value == value and math.abs(value) < math.huge
end

--- Whether a value is a vector with three finite components.
---@param value any
---@return boolean bFinite
local function isFiniteVector(value)
    return isvector(value) and isFinite(value.x) and isFinite(value.y) and isFinite(value.z)
end

--- The record behind a listing, or nil once it has been settled or taken down.
---@realm server
---@param listing Entity|nil Listing entity.
---@return table|nil record
function marauth.marketing:GetRecord(listing)
    if ( !IsValid(listing) ) then return nil end

    return self.listings[listing]
end

--- Whether a player is the seller of a listing, which is to say the character they have loaded put it up.
---@realm server
---@param client Player Player to test.
---@param listing Entity Listing entity.
---@return boolean bSeller
function marauth.marketing:IsSeller(client, listing)
    local record = self:GetRecord(listing)
    if ( !record or !IsValid(client) or !client:IsPlayer() ) then return false end

    local character = client:GetCharacter()

    return istable(character) and character:GetID() == record.characterID
end

--- The seller of a listing, while the character that put it up is still in play.
---@realm server
---@param record table Listing record.
---@return Player|nil seller
---@return table|nil character The seller's character.
function marauth.marketing:GetSeller(record)
    local seller = record.character:GetPlayer()
    if ( !IsValid(seller) ) then return nil end

    return seller, record.character
end

--- Every listing a character has standing.
---@realm server
---@param characterID number Character id.
---@return table listings Listing entities.
function marauth.marketing:GetListingsOf(characterID)
    local found = {}

    for listing, record in pairs(self.listings) do
        if ( !IsValid(listing) ) then
            self.listings[listing] = nil
        elseif ( record.characterID == characterID ) then
            found[#found + 1] = listing
        end
    end

    return found
end

--- Tells a seller's client which listings are theirs, so its nameplates and use prompts read "Your listing". Only the seller is ever sent this.
---@realm server
---@param client Player|nil Seller.
function marauth.marketing:SendOwned(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end

    local character = client:GetCharacter()
    local indices = {}

    if ( istable(character) ) then
        for _, listing in ipairs(self:GetListingsOf(character:GetID())) do
            indices[#indices + 1] = listing:EntIndex()
        end
    end

    net.Start("marauth.marketing.owned")
        net.WriteUInt(#indices, 16)
        for i = 1, #indices do
            net.WriteUInt(indices[i], 32)
        end
    net.Send(client)
end

--- Runs the checks every trade starts with: a living, conscious, unrestrained player with a character whose inventory is loaded and not partway through a transaction.
---@realm server
---@param client Player Player about to trade.
---@return table|nil character
---@return table|nil inventory
---@return string|nil reason Refusal when they may not trade.
function marauth.marketing:GetTrader(client)
    if ( !IsValid(client) or !client:IsPlayer() or !marauth.inventory:CanInteract(client) ) then return nil, nil, "@marketing.trade.unavailable" end
    if ( marauth.frisk and marauth.frisk:IsRestrained(client) ) then return nil, nil, "@marketing.trade.restrained" end

    local character = client:GetCharacter()
    local inventory = client:GetInventory()
    if ( !istable(character) or !istable(inventory) ) then return nil, nil, "@marketing.trade.notready" end
    if ( inventory.bAtomicExchange ) then return nil, nil, "@marketing.trade.transaction" end

    return character, inventory
end

--- Picks the rows a lot is made of: the first `count` rows `GetSellableRows` gives for the chosen row, which leaves issued copies out of the stack. Every row has to be an ordinary backpack row of that inventory: cached, not issued, not held by a transaction, and of an item that may leave its owner.
---@realm server
---@param inventory table Seller's inventory.
---@param rowID any Row the seller chose.
---@param count any How many rows of its stack to sell.
---@return table|nil rows Row ids, the chosen row first.
---@return table|nil definition Item definition of the lot.
---@return string|nil reason Refusal when the lot cannot be listed.
function marauth.marketing:CollectLot(inventory, rowID, count)
    rowID = tonumber(rowID)
    if ( !isFinite(rowID) or !isFinite(count) or count < 1 or count != math.floor(count) ) then return nil, nil, "@marketing.lot.choose" end

    local entry, definition = inventory:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return nil, nil, "@marketing.lot.gone" end
    if ( definition.permanent or definition.soulBound ) then return nil, nil, "@marketing.lot.bound" end

    local stack, issued = self:GetSellableRows(inventory, rowID)
    if ( count > #stack ) then return nil, nil, issued > 0 and "@marketing.lot.issued" or "@marketing.lot.short" end

    local rows = {}
    for i = 1, count do
        local id = stack[i]
        local row = marauth.item.row:Get(id)
        if ( !row or row.class != entry.class or row.invID != inventory.id or row.data["transaction.inventory"] or marauth.inventory.rowLocks[id] ) then
            return nil, nil, "@marketing.lot.busy"
        end

        if ( row.data.bIssued ) then return nil, nil, "@marketing.lot.issued" end

        rows[i] = id
    end

    return rows, definition
end

--- Whether a row is still exactly as its listing left it: the same item, still owned by the seller's inventory but out of its grid, and not held by any transaction. A row the seller's inventory recovered, or that went anywhere else, makes the listing stale.
---@realm server
---@param record table Listing record.
---@param rowID number Row id.
---@return boolean bListed
function marauth.marketing:IsListedRow(record, rowID)
    local row = marauth.item.row:Get(rowID)
    if ( !row or row.class != record.class or row.invID != record.inventoryID ) then return false end
    if ( row.data["transaction.inventory"] or marauth.inventory.rowLocks[rowID] ) then return false end

    local origin = marauth.inventory:Get(record.inventoryID)

    return !istable(origin) or origin:GetItem(rowID) == nil
end

--- Lifts moved rows back out of an inventory and points them at the seller's inventory again, undoing a move that failed partway.
---@realm server
---@param record table Listing record.
---@param inventory table Inventory the rows were moved into.
---@param moved table Row ids that were moved.
function marauth.marketing:RestoreRows(record, inventory, moved)
    for i = 1, #moved do
        inventory:_DetachItem(moved[i])
        marauth.item.row:SetOwner(moved[i], record.inventoryID)
    end
end

--- Moves every row of a listing into an inventory's backpack, stacking where the item allows. All or nothing: if any row has no room, the rows already moved go back to the listing.
---@realm server
---@param record table Listing record.
---@param inventory table Inventory taking the rows.
---@return boolean bMoved
---@return string|nil code `STALE`, `BUSY` or `NO_SPACE` when nothing moved.
function marauth.marketing:MoveRows(record, inventory)
    if ( inventory.bAtomicExchange ) then return false, "BUSY" end

    for i = 1, #record.rows do
        if ( !self:IsListedRow(record, record.rows[i]) ) then return false, "STALE" end
    end

    local placer = inventory:GetPlacer(record.class)
    local moved = {}

    for i = 1, #record.rows do
        local rowID = record.rows[i]
        local x, y = placer()
        if ( !x ) then
            self:RestoreRows(record, inventory, moved)
            return false, "NO_SPACE"
        end

        if ( inventory.id != record.inventoryID ) then
            marauth.item.row:SetOwner(rowID, 0)
        end

        if ( !inventory:_AttachItem(rowID, record.class, x, y) ) then
            marauth.item.row:SetOwner(rowID, record.inventoryID)
            self:RestoreRows(record, inventory, moved)
            return false, "BUSY"
        end

        moved[#moved + 1] = rowID
    end

    inventory:InventoryChanged()

    return true
end

--- Puts what is left of a listing back into the backpack it came from, as far as there is room. Rows that do not fit stay owned by that inventory, which picks them up again the next time it loads.
---@realm server
---@param record table Listing record.
---@return number returned Rows back in the grid.
---@return number kept Rows still waiting for the inventory to load again.
function marauth.marketing:ReturnRows(record)
    local inventory = marauth.inventory:Get(record.inventoryID)
    local listed = {}

    for i = 1, #record.rows do
        if ( self:IsListedRow(record, record.rows[i]) ) then
            listed[#listed + 1] = record.rows[i]
        end
    end

    if ( !istable(inventory) or inventory.bAtomicExchange or #listed == 0 ) then return 0, #listed end

    local placer = inventory:GetPlacer(record.class)
    local returned = 0

    for i = 1, #listed do
        local x, y = placer()
        if ( !x ) then break end

        if ( inventory:_AttachItem(listed[i], record.class, x, y) ) then
            returned = returned + 1
        end
    end

    if ( returned > 0 ) then
        inventory:InventoryChanged()
        marauth.inventory:Save(inventory)
    end

    return returned, #listed - returned
end

--- Ends a listing whose rows have already gone somewhere: forgets it, removes the entity and refreshes the seller's own-listing set.
---@realm server
---@param listing Entity Listing entity.
function marauth.marketing:Settle(listing)
    local record = self.listings[listing]
    self.listings[listing] = nil

    if ( IsValid(listing) and !listing.bMarketingRemoving ) then
        listing:Remove()
    end

    if ( record ) then
        self:SendOwned(self:GetSeller(record))
    end
end

--- Takes a listing down and gives its rows back to the seller's backpack, telling a seller still in play when some of it had no room.
---@realm server
---@param listing Entity Listing entity.
function marauth.marketing:TakeDown(listing)
    local record = self.listings[listing]
    if ( !record ) then return end

    local _, kept = self:ReturnRows(record)
    local seller = self:GetSeller(record)
    local definition = marauth.item:Get(record.class)
    local count = #record.rows

    self:Settle(listing)

    if ( IsValid(seller) and kept > 0 ) then
        seller:Notify(self:PackLot("marketing.takedown.partial", definition, count), MARAUTH_TYPE_WARNING)
    end
end

--- Takes down every listing a character has standing, before they leave play and their inventory is saved.
---@realm server
---@param character table|nil Character leaving play.
function marauth.marketing:TakeDownAll(character)
    if ( !istable(character) ) then return end

    local listings = self:GetListingsOf(character:GetID())
    for i = 1, #listings do
        self:TakeDown(listings[i])
    end
end

--- Handles a listing entity being removed. Settled listings have no record left; anything else, such as the remover or a map cleanup, takes the listing down so the seller keeps their items.
---@realm server
---@param listing Entity Listing entity being removed.
function marauth.marketing:OnListingRemoved(listing)
    if ( !self.listings[listing] ) then return end

    listing.bMarketingRemoving = true
    self:TakeDown(listing)
end

--- Seconds left before a player may list anything again after stealing, or 0. A cooldown that has run out is forgotten on the way.
---@realm server
---@param client Player Player to test.
---@return number seconds
function marauth.marketing:GetStealCooldown(client)
    local expiry = self.stealCooldowns[client:SteamID64()]
    if ( !expiry ) then return 0 end

    local remaining = math.ceil(expiry - CurTime())
    if ( remaining <= 0 ) then
        self.stealCooldowns[client:SteamID64()] = nil
        return 0
    end

    return remaining
end

--- Puts a lot from the seller's backpack up for sale at the point they aimed at, or only on show when `bDisplay` is set and the item allows it (`CanDisplay`). Checks the seller, the steal cooldown, the listing limit, the price, the lot and the spot, creates the listing, and then lifts the rows out of the backpack grid while their `invID` keeps naming the seller's inventory (see the class description). Fires `ModifyMarketListingPrice(client, definition, price, currency)` after the lot is checked and before `CanPlayerMarketItem(client, definition, count, price, currency, bDisplay)`; it may return a replacement price, which is validated again and ignored when invalid. A listing on show asks no price, so neither the price checks nor that hook run for it.
---@realm server
---@param client Player Seller.
---@param rowID any Row the seller chose; the rest of the lot comes from its stack.
---@param count any How many rows of that stack to sell together.
---@param price any Asking price for the whole lot; ignored for a listing on show.
---@param currency any Currency id the price is in; ignored for a listing on show.
---@param contact any Point the seller aimed at.
---@param yaw any Facing of the listing in degrees.
---@param bDisplay? any True to put the lot on show without selling it.
---@return boolean bPlaced
---@return string message What the seller is told: what went up, or why it was refused.
function marauth.marketing:Place(client, rowID, count, price, currency, contact, yaw, bDisplay)
    local character, inventory, reason = self:GetTrader(client)
    if ( !character ) then return false, reason end

    local cooldown = self:GetStealCooldown(client)
    if ( cooldown > 0 ) then
        return false, marauth.language:PackPlural("marketing.place.cooldown", cooldown)
    end

    local limit = MARAUTH_CONFIG_MARKETING_LISTING_LIMIT
    if ( #self:GetListingsOf(character:GetID()) >= limit ) then
        return false, marauth.language:Pack("marketing.place.limit", limit)
    end

    bDisplay = bDisplay == true

    local accepted = 0
    if ( bDisplay ) then
        currency = "default"
    else
        if ( !self:IsCurrency(currency) ) then return false, "@marketing.currency.unknown" end

        local priceReason
        accepted, priceReason = self:ValidatePrice(price, currency)
        if ( !accepted ) then return false, priceReason end
    end

    if ( !isFiniteVector(contact) or !isFinite(yaw) ) then return false, "@marketing.place.blocked" end

    local rows, definition, lotReason = self:CollectLot(inventory, rowID, count)
    if ( !rows ) then return false, lotReason end
    if ( bDisplay and !self:CanDisplay(definition) ) then return false, "@marketing.place.sale_only" end

    if ( !bDisplay ) then
        local override = hook.Run("ModifyMarketListingPrice", client, definition, accepted, currency)
        if ( isnumber(override) ) then
            accepted = self:ValidatePrice(override, currency) or accepted
        end
    end

    local bAllowed, veto = hook.Run("CanPlayerMarketItem", client, definition, #rows, accepted, currency, bDisplay)
    if ( bAllowed == false ) then return false, isstring(veto) and veto or "@marketing.place.refused" end

    local listing = ents.Create(MARAUTH_MARKETING_LISTING_CLASS)
    if ( !IsValid(listing) ) then return false, "@marketing.place.failed" end

    listing:SetItem(definition, #rows, rows[1])

    local mins, maxs = self:GetBounds(listing)
    local position, angles = self:GetPlacement(contact, yaw, mins, maxs)
    local bValid, placeReason = self:CheckPlacement(client, contact, position, angles, mins, maxs, listing)
    if ( !bValid ) then
        listing:Remove()
        return false, placeReason
    end

    local detached = {}
    for i = 1, #rows do
        if ( !inventory:_DetachItem(rows[i]) ) then
            self:RestoreToGrid(inventory, definition.id, detached)
            listing:Remove()
            return false, "@marketing.lot.busy"
        end

        marauth.item.row:SetOwner(rows[i], inventory.id)
        detached[#detached + 1] = rows[i]
    end

    listing:SetPos(position)
    listing:SetAngles(angles)
    listing:SetPrice(accepted)
    listing:SetCurrency(currency)
    listing:SetDisplayOnly(bDisplay)
    listing:Spawn()
    listing:Activate()

    self.listings[listing] = {
        character = character,
        characterID = character:GetID(),
        inventoryID = inventory.id,
        class = definition.id,
        rows = rows,
        price = accepted,
        currency = currency,
        bDisplay = bDisplay,
    }

    inventory:InventoryChanged()
    self:SendOwned(client)

    hook.Run("OnMarketingItemPlaced", client, listing, definition, #rows, accepted, currency, bDisplay)

    if ( bDisplay ) then
        return true, self:PackLot("marketing.placed.show", definition, #rows)
    end

    return true, self:PackLot("marketing.placed.sale", definition, #rows, self:FormatPrice(accepted, currency))
end

--- Puts rows a failed listing had already lifted back into the grid they came from.
---@realm server
---@param inventory table Seller's inventory.
---@param class string Item class of the rows.
---@param rows table Row ids to put back.
function marauth.marketing:RestoreToGrid(inventory, class, rows)
    local placer = inventory:GetPlacer(class)

    for i = 1, #rows do
        local x, y = placer()
        if ( !x ) then break end

        inventory:_AttachItem(rows[i], class, x, y)
    end
end

--- Words a failed move of a listing's rows for the person trying it, taking a stale listing down on the way.
---@realm server
---@param listing Entity Listing entity.
---@param code string Failure code from `MoveRows`.
---@return string reason
function marauth.marketing:DescribeMoveFailure(listing, code)
    if ( code == "NO_SPACE" ) then return "@marketing.move.room" end
    if ( code == "BUSY" ) then return "@marketing.trade.transaction" end

    self:TakeDown(listing)

    return "@marketing.listing.gone"
end

--- Buys a listing: the price leaves the money the buyer carries and lands in the money the seller carries, the rows go into the buyer's backpack and the listing is gone. It all happens inside one server tick, so nothing else can act on the listing halfway through. `expected` is the price the buyer's menu showed; a listing whose price or currency has changed since is refused rather than charged at the new price.
---@realm server
---@param client Player Buyer.
---@param listing Entity Listing being bought.
---@param expected? table `{ price, currency }` the buyer agreed to.
---@return boolean bBought
---@return string message What the buyer is told.
function marauth.marketing:Purchase(client, listing, expected)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end

    local character, inventory, reason = self:GetTrader(client)
    if ( !character ) then return false, reason end
    if ( character:GetID() == record.characterID ) then return false, "@marketing.purchase.own" end
    if ( record.bDisplay ) then return false, "@marketing.purchase.notsale" end

    local price, currency = record.price, record.currency
    if ( istable(expected) and ( expected.price != price or expected.currency != currency ) ) then
        return false, marauth.language:Pack("marketing.purchase.changed", self:FormatPrice(price, currency))
    end

    local seller, sellerCharacter = self:GetSeller(record)
    if ( !IsValid(seller) ) then
        self:TakeDown(listing)
        return false, "@marketing.purchase.gone"
    end

    local bAllowed, veto = hook.Run("CanPlayerPurchaseMarketItem", client, listing, seller)
    if ( bAllowed == false ) then return false, isstring(veto) and veto or "@marketing.purchase.refused" end

    if ( character.bAtomicCurrency or sellerCharacter.bAtomicCurrency ) then return false, "@marketing.purchase.transfer" end
    if ( !character:HasCurrency(price, currency) ) then return false, marauth.language:Pack("marketing.purchase.afford", self:FormatPrice(price, currency)) end

    local bMoved, code = self:MoveRows(record, inventory)
    if ( !bMoved ) then return false, self:DescribeMoveFailure(listing, code) end

    local definition = marauth.item:Get(record.class)
    local name = self:GetLotName(definition, #record.rows)

    if ( !character:TakeCurrency(price, currency, "Bought " .. name .. " at a market listing") ) then
        self:RestoreRows(record, inventory, record.rows)
        return false, "@marketing.purchase.nomoney"
    end

    if ( !sellerCharacter:GiveCurrency(price, currency, "Sold " .. name .. " at a market listing") ) then
        character:GiveCurrency(price, currency, "Refunded a market purchase")
        self:RestoreRows(record, inventory, record.rows)
        return false, "@marketing.purchase.unpaid"
    end

    marauth.character:Save(character)
    marauth.character:Save(sellerCharacter)

    self:Settle(listing)

    seller:Notify(self:PackLot("marketing.purchase.sold", definition, #record.rows, self:FormatPrice(price, currency)), MARAUTH_TYPE_SUCCESS)
    hook.Run("OnMarketingItemPurchased", client, seller, definition, #record.rows, price, currency)

    return true, self:PackLot("marketing.purchase.bought", definition, #record.rows, self:FormatPrice(price, currency))
end

--- Steals a listing whose seller is not within `MARAUTH_CONFIG_MARKETING_OWNER_DISTANCE` of it. The thief may not list anything of their own for `MARAUTH_CONFIG_MARKETING_STEAL_COOLDOWN` seconds afterwards, and the seller is told it went.
---@realm server
---@param client Player Thief.
---@param listing Entity Listing being stolen.
---@return boolean bStolen
---@return string message What the thief is told.
function marauth.marketing:Steal(client, listing)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end

    local character, inventory, reason = self:GetTrader(client)
    if ( !character ) then return false, reason end
    if ( character:GetID() == record.characterID ) then return false, "@marketing.steal.own" end

    local seller = self:GetSeller(record)
    local distance = MARAUTH_CONFIG_MARKETING_OWNER_DISTANCE
    if ( IsValid(seller) and seller:Alive() and seller:GetPos():DistToSqr(listing:GetPos()) <= distance * distance ) then
        return false, "@marketing.steal.nearby"
    end

    local bAllowed, veto = hook.Run("CanPlayerStealMarketItem", client, listing, seller)
    if ( bAllowed == false ) then return false, isstring(veto) and veto or "@marketing.steal.refused" end

    local bMoved, code = self:MoveRows(record, inventory)
    if ( !bMoved ) then return false, self:DescribeMoveFailure(listing, code) end

    local definition = marauth.item:Get(record.class)
    local cooldown = MARAUTH_CONFIG_MARKETING_STEAL_COOLDOWN

    if ( cooldown > 0 ) then
        self.stealCooldowns[client:SteamID64()] = CurTime() + cooldown
    end

    self:Settle(listing)

    if ( IsValid(seller) ) then
        seller:Notify(self:PackLot("marketing.steal.stolen", definition, #record.rows), MARAUTH_TYPE_ALERT)
    end

    hook.Run("OnMarketingItemStolen", client, seller, definition, #record.rows)

    return true, self:PackLot("marketing.steal.stole", definition, #record.rows)
end

--- Confiscates a listing of contraband for someone the schema lets do so (see `CanConfiscate`), wherever its seller is. The rows go into the confiscator's backpack without payment or a steal cooldown, the seller is told, and `OnMarketingItemConfiscated` hands the schema the rows and the seller's character so it can record the seizure.
---@realm server
---@param client Player Player confiscating it.
---@param listing Entity Listing being confiscated.
---@return boolean bConfiscated
---@return string message What the confiscator is told.
function marauth.marketing:Confiscate(client, listing)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end

    local character, inventory, reason = self:GetTrader(client)
    if ( !character ) then return false, reason end
    if ( character:GetID() == record.characterID ) then return false, "@marketing.confiscate.own" end
    if ( !self:CanConfiscate(client, listing) ) then return false, "@marketing.confiscate.refused" end

    local bMoved, code = self:MoveRows(record, inventory)
    if ( !bMoved ) then return false, self:DescribeMoveFailure(listing, code) end

    local seller = self:GetSeller(record)
    local definition = marauth.item:Get(record.class)

    self:Settle(listing)

    if ( IsValid(seller) ) then
        seller:Notify(self:PackLot("marketing.confiscate.notice", definition, #record.rows), MARAUTH_TYPE_ALERT)
    end

    hook.Run("OnMarketingItemConfiscated", client, seller, definition, record.rows, record.character)

    return true, self:PackLot("marketing.confiscate.done", definition, #record.rows)
end

--- The seller takes their listing back into their own backpack.
---@realm server
---@param client Player Seller.
---@param listing Entity Listing being taken back.
---@return boolean bWithdrawn
---@return string message What the seller is told.
function marauth.marketing:Withdraw(client, listing)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end

    local character, inventory, reason = self:GetTrader(client)
    if ( !character ) then return false, reason end
    if ( character:GetID() != record.characterID ) then return false, "@marketing.listing.notowner" end

    local bMoved, code = self:MoveRows(record, inventory)
    if ( !bMoved ) then
        if ( code == "NO_SPACE" ) then return false, "@marketing.withdraw.noroom" end

        return false, self:DescribeMoveFailure(listing, code)
    end

    local definition = marauth.item:Get(record.class)

    self:Settle(listing)

    hook.Run("OnMarketingItemWithdrawn", client, definition, #record.rows)

    return true, self:PackLot("marketing.withdraw.back", definition, #record.rows)
end

--- The seller asks a different price for their listing.
---@realm server
---@param client Player Seller.
---@param listing Entity Listing entity.
---@param price any New asking price.
---@return boolean bChanged
---@return string message What the seller is told.
function marauth.marketing:SetPrice(client, listing, price)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end
    if ( !self:IsSeller(client, listing) ) then return false, "@marketing.listing.notowner" end
    if ( record.bDisplay ) then return false, "@marketing.listing.display" end

    local accepted, reason = self:ValidatePrice(price, record.currency)
    if ( !accepted ) then return false, reason end

    record.price = accepted
    listing:SetPrice(accepted)

    return true, marauth.language:Pack("marketing.price.now", self:FormatPrice(accepted, record.currency))
end

--- The seller asks for their listing's price in another currency. The amount stays the same.
---@realm server
---@param client Player Seller.
---@param listing Entity Listing entity.
---@param currency any New currency id.
---@return boolean bChanged
---@return string message What the seller is told.
function marauth.marketing:SetCurrency(client, listing, currency)
    local record = self:GetRecord(listing)
    if ( !record ) then return false, "@marketing.listing.gone" end
    if ( !self:IsSeller(client, listing) ) then return false, "@marketing.listing.notowner" end
    if ( record.bDisplay ) then return false, "@marketing.listing.display" end
    if ( !self:IsCurrency(currency) ) then return false, "@marketing.currency.unknown" end

    record.currency = currency
    listing:SetCurrency(currency)

    return true, marauth.language:Pack("marketing.price.now", self:FormatPrice(record.price, currency))
end

--- What a buyer can tell about the condition of the items in a listing, one line per item.
---@realm server
---@param listing Entity Listing entity.
---@return string text
function marauth.marketing:DescribeCondition(listing)
    local record = self:GetRecord(listing)
    local definition = IsValid(listing) and listing:GetItemDefinition() or nil
    if ( !record or !istable(definition) ) then return "@marketing.condition.unknown" end

    local lines = {}
    for i = 1, #record.rows do
        local value, maximum = marauth.durability:Resolve(record.rows[i], definition)
        if ( value != nil ) then
            lines[#lines + 1] = marauth.language:Pack("marketing.condition.item", i, value <= 0 and "@marketing.condition.broken" or string.format("%g / %g", value, maximum))
        end
    end

    if ( #lines == 0 ) then return "@marketing.condition.unknown" end

    return table.concat(lines, "\n")
end
