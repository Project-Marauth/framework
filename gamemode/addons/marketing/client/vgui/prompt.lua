--- The price prompt **Market** opens over the inventory, in the same dark box as the split dialog: how many of the stack go into the lot, what the whole lot costs and, when the server has more than one currency, which currency. An item that may go on show (`canMarketDisplay`) also gets a **Not for sale** box, which puts it up without a price. **Place** hands the lot to the placement preview; **Cancel** or Escape closes it, and so does the inventory closing or the item leaving the backpack.
---@realm client

DEFINE_BASECLASS("DFrame")

local PROMPT = {}

local MIN_WIDTH = 150
local PADDING = 6
local GAP = 4
local SLIDER_HEIGHT = 8
local ENTRY_HEIGHT = 14
local CURRENCY_WIDTH = 40
local BUTTON_WIDTH = 40
local BUTTON_HEIGHT = 10
local SOUND_REFUSED = "buttons/button10.wav"

--- Sets up the frame itself. Everything inside is built by `Configure`, which the owner calls on the finished panel.
function PROMPT:Init()
    self:SetTitle("")
    self:ShowCloseButton(false)
    self:SetDraggable(false)
    self:SetSize(ScreenScale(MIN_WIDTH), ScreenScale(80))
end

--- Builds the prompt for a backpack row. Called once by `marauth.marketing:OpenPrompt`.
---@realm client
---@param definition table Item definition.
---@param rowID number Row the player chose.
---@param stackCount number Rows of its stack that may be sold.
function PROMPT:Configure(definition, rowID, stackCount)
    self.definition = definition
    self.rowID = rowID
    self.stackCount = stackCount
    self.count = 1
    self.currencies = marauth.marketing:GetCurrencies()
    self.currencyIndex = 1

    local padding = ScreenScale(PADDING)
    local gap = ScreenScale(GAP)

    local title = self:Add("marauth.text")
    title:SetFont("marauth.tab.title")
    title:SetTextColor(MARAUTH_COLOR_GRAY_LIGHT)
    title:SetText(marauth.language:Get("marketing.prompt.title", string.upper(marauth.marketing:GetLotText(definition, 1))))
    title:SizeToContents()
    title:SetPos(padding, padding)

    self:SetWide(math.max(ScreenScale(MIN_WIDTH), title:GetWide() + padding * 2))

    local width = self:GetWide() - padding * 2
    local y = padding + title:GetTall() + gap * 2

    if ( stackCount > 1 ) then
        y = self:BuildQuantity(padding, y, width) + gap * 2
    end

    if ( marauth.marketing:CanDisplay(definition) ) then
        y = self:BuildDisplay(padding, y, width) + gap * 2
    end

    y = self:BuildPrice(padding, y, width) + gap * 2

    self:BuildButtons(y)
    self:SetTall(y + ScreenScale(BUTTON_HEIGHT) + padding)
    self:Center()
    self:MakePopup()
    self:Refresh()

    self.entry:RequestFocus()
end

--- Adds the quantity readout and its slider, from one to the whole stack.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width of the row.
---@return number bottom Bottom edge of the slider.
function PROMPT:BuildQuantity(x, y, width)
    local readout = self:Add("marauth.text")
    readout:SetFont("marauth.text")
    readout:SetTextColor(MARAUTH_COLOR_WHITE_70)
    readout:SetPos(x, y)
    self.quantity = readout

    y = y + draw.GetFontHeight("marauth.text") + ScreenScale(GAP)

    local slider = self:Add("DSlider")
    slider:SetPos(x, y)
    slider:SetSize(width, ScreenScale(SLIDER_HEIGHT))
    slider:SetLockY(0.5)
    slider:SetSlideX(0)

    slider.OnValueChanged = function(_, fraction)
        self:SetCount(1 + math.Round(math.Clamp(fraction, 0, 1) * ( self.stackCount - 1 )))
    end

    slider.Paint = function(_, sliderWidth, sliderHeight)
        marauth.render.Draw(2, 0, sliderHeight / 2 - 1, sliderWidth, 2, MARAUTH_COLOR_WHITE_30)
    end

    return y + slider:GetTall()
end

--- Adds the **Not for sale** box: ticked, the lot goes up on show with no price, and the price entry stands idle.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width of the row.
---@return number bottom Bottom edge of the box.
function PROMPT:BuildDisplay(x, y, width)
    local toggle = self:Add("DButton")
    toggle:SetText("")
    toggle:SetPos(x, y)
    toggle:SetSize(width, draw.GetFontHeight("marauth.text"))

    toggle.Paint = function(button, buttonWidth, buttonHeight)
        local box = math.floor(buttonHeight * 0.7)
        local boxY = math.floor((buttonHeight - box) / 2)
        local color = button:IsHovered() and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_70

        marauth.render.Draw(0, 0, boxY, box, box, button:IsHovered() and MARAUTH_COLOR_WHITE_60 or MARAUTH_COLOR_WHITE_30)
        marauth.render.Draw(0, 1, boxY + 1, box - 2, box - 2, MARAUTH_COLOR_BLACK_70)

        if ( self.bDisplay ) then
            marauth.render.Draw(0, 3, boxY + 3, box - 6, box - 6, MARAUTH_COLOR_WHITE)
        end

        draw.SimpleText(marauth.language:Get("marketing.prompt.display"), "marauth.text", box + ScreenScale(GAP), buttonHeight / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    toggle.DoClick = function()
        self:SetDisplay(!self.bDisplay)
    end

    return y + toggle:GetTall()
end

--- Chooses between selling the lot and only putting it on show.
---@realm client
---@param bDisplay boolean
function PROMPT:SetDisplay(bDisplay)
    self.bDisplay = bDisplay
    self.bRefused = false
    self.entry:SetEnabled(!bDisplay)
    self.priceCaption:SetTextColor(bDisplay and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_70)
    self.currency:SetEnabled(!bDisplay and #self.currencies > 1)

    if ( bDisplay ) then
        self.entry:KillFocus()
    else
        self.entry:RequestFocus()
    end

    self:Refresh()
end

--- Adds the price caption, the price entry with its currency beside it, and the hint line underneath.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width of the row.
---@return number bottom Bottom edge of the hint line.
function PROMPT:BuildPrice(x, y, width)
    local caption = self:Add("marauth.text")
    caption:SetFont("marauth.text")
    caption:SetTextColor(MARAUTH_COLOR_WHITE_70)
    caption:SetText(marauth.language:Get(#self.currencies > 1 and "marketing.prompt.price_currency" or "marketing.prompt.price"))
    caption:SizeToContents()
    caption:SetPos(x, y)
    self.priceCaption = caption

    y = y + caption:GetTall() + ScreenScale(GAP)

    local currencyWidth = ScreenScale(CURRENCY_WIDTH)
    local entry = self:Add("DTextEntry")
    entry:SetPos(x, y)
    entry:SetSize(width - currencyWidth - ScreenScale(GAP), ScreenScale(ENTRY_HEIGHT))
    entry:SetFont("marauth.marketing.entry")
    entry:SetTextColor(MARAUTH_COLOR_WHITE)
    entry:SetCursorColor(MARAUTH_COLOR_WHITE)
    entry:SetHighlightColor(MARAUTH_COLOR_WHITE_30)
    entry:SetNumeric(true)
    entry:SetDrawLanguageID(false)
    entry:SetUpdateOnType(true)
    entry.Paint = self.PaintEntry

    entry.OnValueChange = function()
        self:Refresh()
    end

    entry.OnEnter = function()
        self:Submit()
    end

    self.entry = entry

    local currency = self:Add("DButton")
    currency:SetText("")
    currency:SetPos(x + width - currencyWidth, y)
    currency:SetSize(currencyWidth, entry:GetTall())
    currency:SetEnabled(#self.currencies > 1)

    currency.Paint = function(button, buttonWidth, buttonHeight)
        local color = self.bDisplay and MARAUTH_COLOR_WHITE_30 or button:IsEnabled() and button:IsHovered() and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_70
        draw.SimpleText(marauth.marketing:GetCurrencyLabel(self:GetCurrency()), "marauth.text", 0, buttonHeight / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    currency.DoClick = function()
        self:CycleCurrency()
    end

    self.currency = currency

    y = y + entry:GetTall() + ScreenScale(GAP)

    local hint = self:Add("marauth.text")
    hint:SetFont("marauth.text")
    hint:SetPos(x, y)
    self.hint = hint

    return y + draw.GetFontHeight("marauth.text")
end

--- Adds Cancel on the left and Place on the right of the bottom row.
---@realm client
---@param y number Top edge of the row.
function PROMPT:BuildButtons(y)
    local padding = ScreenScale(PADDING)

    local cancel = self:Add("DButton")
    cancel:SetText("")
    cancel:SetSize(ScreenScale(BUTTON_WIDTH), ScreenScale(BUTTON_HEIGHT))
    cancel:SetPos(padding, y)

    cancel.Paint = function(button, buttonWidth, buttonHeight)
        local color = button:IsHovered() and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE_70
        draw.SimpleText(marauth.language:Get("marketing.prompt.cancel"), "marauth.text", 0, buttonHeight / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    cancel.DoClick = function()
        self:Remove()
    end

    local place = self:Add("DButton")
    place:SetText("")
    place:SetSize(ScreenScale(BUTTON_WIDTH), ScreenScale(BUTTON_HEIGHT))
    place:SetPos(self:GetWide() - padding - place:GetWide(), y)

    place.Paint = function(button, buttonWidth, buttonHeight)
        local color = button:IsHovered() and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_GRAY_LIGHT
        draw.SimpleText(marauth.language:Get("marketing.prompt.place"), "marauth.text", buttonWidth, buttonHeight / 2, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    place.DoClick = function()
        self:Submit()
    end
end

--- The currency the lot is priced in.
---@realm client
---@return string currency Currency id.
function PROMPT:GetCurrency()
    return self.currencies[self.currencyIndex] or "default"
end

--- Moves to the next registered currency.
---@realm client
function PROMPT:CycleCurrency()
    if ( #self.currencies < 2 ) then return end

    self.currencyIndex = self.currencyIndex % #self.currencies + 1
    self:Refresh()
end

--- Sets how many of the stack go into the lot.
---@realm client
---@param count number Rows in the lot.
function PROMPT:SetCount(count)
    count = math.Clamp(math.floor(count), 1, self.stackCount)
    if ( count == self.count ) then return end

    self.count = count
    self:Refresh()
end

--- The price typed so far, if it is one a listing may ask.
---@realm client
---@return number|nil price
---@return string|nil reason Why it is refused.
function PROMPT:GetPrice()
    return marauth.marketing:ValidatePrice(self.entry:GetValue(), self:GetCurrency())
end

--- Rewrites the quantity readout and the hint line: what buyers will pay once a valid price is typed, the price limits until then, in red once a refused price has been submitted.
---@realm client
function PROMPT:Refresh()
    if ( IsValid(self.quantity) ) then
        self.quantity:SetText(marauth.language:Get("marketing.prompt.selling", self.count, self.stackCount))
        self.quantity:SizeToContents()
    end

    local currency = self:GetCurrency()
    local price, reason = self:GetPrice()
    local text = marauth.language:Get("marketing.prompt.buyers", price and marauth.marketing:FormatPrice(price, currency) or "", marauth.marketing:GetLotText(self.definition, self.count))
    local color = MARAUTH_COLOR_WHITE_70

    if ( self.bDisplay ) then
        text = marauth.language:Get("marketing.prompt.display_hint")
    elseif ( !price ) then
        text = marauth.language:Translate(reason)
        color = self.bRefused and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE_30
    end

    self.hint:SetTextColor(color)
    self.hint:SetText(text)
    self.hint:SizeToContents()
end

--- Hands the lot to the placement preview, or turns the hint red when the price is refused. A lot on show goes without a price.
---@realm client
function PROMPT:Submit()
    if ( self.bDisplay ) then
        marauth.marketing:StartPlacement({
            definition = self.definition,
            rowID = self.rowID,
            count = self.count,
            price = 0,
            currency = "default",
            bDisplay = true,
        })

        return
    end

    local price = self:GetPrice()
    if ( !price ) then
        self.bRefused = true
        self:Refresh()
        surface.PlaySound(SOUND_REFUSED)
        return
    end

    marauth.marketing:StartPlacement({
        definition = self.definition,
        rowID = self.rowID,
        count = self.count,
        price = price,
        currency = self:GetCurrency(),
    })
end

--- Closes the prompt once the inventory it belongs to is gone or the item has left the backpack.
---@realm client
function PROMPT:Think()
    BaseClass.Think(self)

    local tab = marauth.ui.tab
    local inventory = marauth.client:GetInventory()

    if ( !IsValid(tab) or tab.bClosing or !istable(inventory) or inventory:GetItem(self.rowID) == nil ) then
        self:Remove()
    end
end

--- Keeps the price entry on the same restrained palette as the rest of the inventory: a dark well with a hairline that brightens while focused.
---@realm client
---@param width number
---@param height number
function PROMPT:PaintEntry(width, height)
    marauth.render.Draw(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_60)
    marauth.render.Draw(0, 0, height - 1, width, 1, self:HasFocus() and MARAUTH_COLOR_WHITE_60 or MARAUTH_COLOR_WHITE_20)
    self:DrawTextEntryText(self:IsEnabled() and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE)

    if ( self:GetText() == "" ) then
        draw.SimpleText(marauth.language:Get("marketing.price.placeholder"), "marauth.marketing.entry", ScreenScale(3), height / 2, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

--- Draws the dark rounded box behind the prompt.
---@realm client
---@param width number
---@param height number
function PROMPT:Paint(width, height)
    marauth.render.Draw(4, 0, 0, width, height, MARAUTH_COLOR_BLACK_70)
end

--- Forgets the prompt once it is gone.
---@realm client
function PROMPT:OnRemove()
    if ( marauth.marketing.prompt == self ) then
        marauth.marketing.prompt = nil
    end
end

vgui.Register("marauth.marketing.prompt", PROMPT, "DFrame")
