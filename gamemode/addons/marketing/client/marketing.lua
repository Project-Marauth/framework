---@class marauth.marketing
--- Client half of selling items: the price prompt **Market** opens, the placement preview that follows it, the seller's price entry in the entity menu, and the set of listings the server says belong to the local player. The preview is a translucent, wireframed ghost of the item that follows the camera's aim, turns with the mouse wheel and reddens where the item cannot stand; left click asks the server to set it down there, right click gives up.
---@realm client
---@field owned table<number, boolean> Entity indices of the local player's own listings, as the server last sent them.
---@field placement table|nil The running placement preview, or nil.
---@field prompt Panel|nil The open price prompt, or nil.
marauth.marketing.owned = marauth.marketing.owned or {}

local GHOST_ALPHA = 0.45
local WIRE_ALPHA = 0.3
local VALID_TINT = { 1, 1, 1 }
local INVALID_TINT = { 1, 0.2, 0.2 }
local WIRE_VALID_TINT = { 0.8, 0.85, 0.9 }
local WIRE_INVALID_TINT = { 1, 0.3, 0.3 }
local TRACE_LENGTH = 512
local ROTATE_STEP = 15
local FINE_ROTATE_STEP = 5
local PENDING_TIMEOUT = 5
local HINT_TEXT = "marketing.hint.controls"
local HINT_HEIGHT_FRACTION = 0.84
local FALLBACK_MODEL = "models/props_junk/cardboard_box004a.mdl"
local SOUND_PLACED = "physics/cardboard/cardboard_box_impact_soft2.wav"

--- Replaces the set of listings that belong to the local player.
---@realm client
---@param indices table Entity indices from the server.
function marauth.marketing:SetOwned(indices)
    self.owned = {}

    for i = 1, #indices do
        local index = tonumber(indices[i])
        if ( index ) then
            self.owned[index] = true
        end
    end
end

--- Whether a listing belongs to the local player.
---@realm client
---@param listing Entity Listing entity.
---@return boolean bOwned
function marauth.marketing:IsOwnListing(listing)
    return IsValid(listing) and self.owned[listing:EntIndex()] == true
end

--- Whether the local player carries enough money for a listing's price.
---@realm client
---@param client Player Local player.
---@param listing Entity Listing entity.
---@return boolean bAffordable
function marauth.marketing:CanAfford(client, listing)
    local character = IsValid(client) and client:GetCharacter() or nil
    if ( !istable(character) ) then return false end

    return character:HasCurrency(listing:GetPrice(), listing:GetCurrency())
end

--- Opens the price prompt for a backpack row, closing any prompt already open. The quantity it offers counts only the rows of the stack that may be sold, so issued copies never go into a lot.
---@realm client
---@param definition table Item definition.
---@param rowID number Row the player chose.
function marauth.marketing:OpenPrompt(definition, rowID)
    if ( IsValid(self.prompt) ) then
        self.prompt:Remove()
    end

    local inventory = marauth.client:GetInventory()
    if ( !istable(inventory) ) then return end

    local sellable = #self:GetSellableRows(inventory, rowID)
    if ( sellable < 1 ) then return end

    local prompt = vgui.Create("marauth.marketing.prompt")
    if ( !IsValid(prompt) ) then return end

    prompt:Configure(definition, rowID, sellable)
    self.prompt = prompt
end

--- Closes the price prompt when one is open.
---@realm client
---@return boolean bClosed
function marauth.marketing:ClosePrompt()
    if ( !IsValid(self.prompt) ) then return false end

    self.prompt:Remove()
    self.prompt = nil

    return true
end

--- The seller's price entry for **Change price**, worded for the listing and bounded by the price limits.
---@realm client
---@param panel Panel Entity menu panel.
---@param choice table Server-projected action choice; `data` holds the current price and currency.
function marauth.marketing:ShowPriceInput(panel, choice)
    local data = istable(choice.data) and choice.data or {}
    local currency = data.currency

    panel:ShowAmount(choice, {
        body = marauth.language:Get("marketing.price.ask", panel.title, self:FormatPrice(MARAUTH_CONFIG_MARKETING_PRICE_MIN, currency), self:FormatPrice(MARAUTH_CONFIG_MARKETING_PRICE_MAX, currency)),
        placeholder = marauth.language:Get("marketing.price.placeholder"),
        default = data.price,
        minimum = MARAUTH_CONFIG_MARKETING_PRICE_MIN,
        maximum = MARAUTH_CONFIG_MARKETING_PRICE_MAX,
        confirm = function(amount)
            return marauth.language:Get("marketing.price.confirm", self:FormatPrice(amount, currency), panel.title)
        end,
        confirmLabel = marauth.language:Get("marketing.price.change"),
    })
end

--- Returns the wireframe material, created on first use so it never binds before the material system is ready.
---@realm client
---@return IMaterial material
function marauth.marketing:GetWireframeMaterial()
    if ( !self.wireframe ) then
        self.wireframe = Material("models/wireframe")
    end

    return self.wireframe
end

--- Starts placing a lot the player has priced, or chose to put on show only: closes the inventory and the prompt, and puts a ghost of the item where the camera aims.
---@realm client
---@param lot table `{ definition, rowID, count, price, currency, bDisplay }` from the price prompt.
function marauth.marketing:StartPlacement(lot)
    self:ClearPlacement()
    self:ClosePrompt()

    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Close()
    end

    local definition = lot.definition
    local model = self:GetLotModel(definition, lot.rowID) or FALLBACK_MODEL
    local ghost = ClientsideModel(model, RENDERGROUP_TRANSLUCENT)
    if ( !IsValid(ghost) ) then return end

    ghost:SetNoDraw(true)
    ghost:SetSkin(tonumber(definition.skin) or 0)

    local mins, maxs = self:GetBounds(ghost)
    local character = marauth.client:GetCharacter()

    self.placement = {
        definition = definition,
        rowID = lot.rowID,
        count = lot.count,
        price = lot.price,
        currency = lot.currency,
        bDisplay = lot.bDisplay == true,
        ghost = ghost,
        mins = mins,
        maxs = maxs,
        characterID = istable(character) and character:GetID() or 0,
        yaw = math.NormalizeAngle(EyeAngles().y + 180),
        bValid = false,
    }
end

--- Ends the placement preview and removes its ghost.
---@realm client
function marauth.marketing:ClearPlacement()
    local placement = self.placement
    self.placement = nil

    if ( placement and IsValid(placement.ghost) ) then
        placement.ghost:Remove()
    end
end

--- Whether a placement preview is running.
---@realm client
---@return boolean bPlacing
function marauth.marketing:IsPlacing()
    return self.placement != nil
end

--- Whether the preview has to end because the player can no longer set the item down: they died, went down, got in a vehicle, changed character or no longer have the item.
---@param client Player Local player.
---@param placement table Running preview.
---@return boolean bAbandon
local function shouldAbandon(client, placement)
    if ( !IsValid(client) or !client:Alive() or client:IsRagdolled() or client:InVehicle() ) then return true end
    if ( !marauth.inventory:CanInteract(client) ) then return true end

    local character = client:GetCharacter()
    if ( !istable(character) or character:GetID() != placement.characterID ) then return true end

    local inventory = client:GetInventory()

    return !istable(inventory) or inventory:GetItem(placement.rowID) == nil
end

--- Moves the ghost to wherever the camera aims and checks whether the item could stand there. Called from a render hook, so the camera position is this frame's even in third person.
---@realm client
function marauth.marketing:UpdatePlacement()
    local placement = self.placement
    if ( !placement ) then return end

    local client = marauth.client
    if ( shouldAbandon(client, placement) or !IsValid(placement.ghost) ) then
        self:ClearPlacement()
        return
    end

    local origin = EyePos()
    local trace = util.TraceLine({
        start = origin,
        endpos = origin + EyeVector() * TRACE_LENGTH,
        filter = client,
        mask = MASK_SOLID,
    })

    placement.bVisible = trace.Hit and !trace.HitSky
    if ( !placement.bVisible ) then
        placement.bValid = false
        placement.reason = "@marketing.place.aim"
        return
    end

    local position, angles = self:GetPlacement(trace.HitPos, placement.yaw, placement.mins, placement.maxs)
    local bValid, reason = self:CheckPlacement(client, trace.HitPos, position, angles, placement.mins, placement.maxs)

    placement.contact = trace.HitPos
    placement.bValid = bValid
    placement.reason = reason

    placement.ghost:SetPos(position)
    placement.ghost:SetAngles(angles)
end

--- Draws the ghost once with a colour tint and blend.
---@param ghost Entity Clientside model.
---@param tint table `{ r, g, b }` in 0 to 1.
---@param alpha number Blend.
local function drawTinted(ghost, tint, alpha)
    render.SetColorModulation(tint[1], tint[2], tint[3])
    render.SetBlend(alpha)
    ghost:DrawModel()
end

--- Draws the ghost: a depth-only pass so the translucent model hides its own far side, the tinted model, then a faint wireframe over it.
---@realm client
function marauth.marketing:DrawPlacement()
    local placement = self.placement
    if ( !placement or !placement.bVisible or !IsValid(placement.ghost) ) then return end

    local ghost = placement.ghost
    local bValid = placement.bValid

    render.OverrideColorWriteEnable(true, false)
    ghost:DrawModel()
    render.OverrideColorWriteEnable(false)

    drawTinted(ghost, bValid and VALID_TINT or INVALID_TINT, GHOST_ALPHA)

    render.MaterialOverride(self:GetWireframeMaterial())
    drawTinted(ghost, bValid and WIRE_VALID_TINT or WIRE_INVALID_TINT, WIRE_ALPHA)
    render.MaterialOverride()

    render.SetBlend(1)
    render.SetColorModulation(1, 1, 1)
end

--- Draws what is being set down, at what price, and the controls along the bottom of the screen. While the spot is refused the first line says why instead.
---@realm client
function marauth.marketing:DrawPlacementHint()
    local placement = self.placement
    if ( !placement ) then return end

    local x = ScrW() * 0.5
    local y = ScrH() * HINT_HEIGHT_FRACTION
    local lineHeight = draw.GetFontHeight("marauth.marketing.hint")
    local name = self:GetLotText(placement.definition, placement.count)
    local status = placement.bDisplay and marauth.language:Get("marketing.hint.show", name) or marauth.language:Get("marketing.hint.sale", name, self:FormatPrice(placement.price, placement.currency))
    local statusColor = MARAUTH_COLOR_WHITE

    if ( !placement.bValid and placement.reason ) then
        status = marauth.language:Translate(placement.reason)
        statusColor = MARAUTH_COLOR_ERROR
    end

    local shadow = ColorAlpha(MARAUTH_COLOR_BLACK, 200)
    local hint = marauth.language:Get(HINT_TEXT)

    draw.SimpleText(status, "marauth.marketing.hint", x + 1, y - lineHeight + 1, shadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(status, "marauth.marketing.hint", x, y - lineHeight, statusColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(hint, "marauth.marketing.hint", x + 1, y + 1, shadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(hint, "marauth.marketing.hint", x, y, MARAUTH_COLOR_GRAY_LIGHT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Turns the ghost by one wheel notch, or by a finer step while the sprint key is held.
---@realm client
---@param direction number 1 or -1.
function marauth.marketing:RotatePlacement(direction)
    local placement = self.placement
    if ( !placement ) then return end

    local step = marauth.client:KeyDown(IN_SPEED) and FINE_ROTATE_STEP or ROTATE_STEP
    placement.yaw = math.NormalizeAngle(placement.yaw + direction * step)
end

--- Asks the server to set the item down where the ghost stands. A refused spot is explained locally with the reason the server would give, and the preview stays open either way until the server accepts.
---@realm client
function marauth.marketing:ConfirmPlacement()
    local placement = self.placement
    if ( !placement ) then return end
    if ( placement.pendingUntil and placement.pendingUntil > RealTime() ) then return end

    if ( !placement.bValid or !placement.contact ) then
        marauth.client:Notify(placement.reason or "@marketing.place.blocked", MARAUTH_TYPE_ALERT)
        return
    end

    placement.pendingUntil = RealTime() + PENDING_TIMEOUT

    net.Start("marauth.marketing.place")
        net.WriteUInt(placement.rowID, 32)
        net.WriteUInt(placement.count, 32)
        net.WriteDouble(placement.price)
        net.WriteString(placement.currency)
        net.WriteVector(placement.contact)
        net.WriteFloat(placement.yaw)
        net.WriteBool(placement.bDisplay)
    net.SendToServer()
end

--- Handles the server's answer to a placement: the preview closes once the item is standing, and stays open with the reason when it was refused.
---@realm client
---@param bPlaced boolean Whether the listing went up.
---@param message? string What went up, or why it was refused.
function marauth.marketing:OnPlacementResult(bPlaced, message)
    local bMessage = isstring(message) and message != ""

    if ( bPlaced ) then
        self:ClearPlacement()
        surface.PlaySound(SOUND_PLACED)

        if ( bMessage ) then
            marauth.client:Notify(message, MARAUTH_TYPE_SUCCESS)
        end

        return
    end

    if ( self.placement ) then
        self.placement.pendingUntil = nil
    end

    if ( bMessage ) then
        marauth.client:Notify(message, MARAUTH_TYPE_ALERT)
    end
end
