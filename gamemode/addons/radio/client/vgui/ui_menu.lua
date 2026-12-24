--- Compact radio controls with one-click presets and an a separate custom-frequency prompt.
---@realm client

---@class marauth.radio.menu : EditablePanel
local MENU = {}

function MENU:Init()
    marauth.radio:RefreshSettings()
    self:MakePopup()
    self:SetKeyboardInputEnabled(false)
    self.rows = {}
    self.buttons = {}
    self.list = vgui.Create("DScrollPanel", self)
    self:BuildControls()
    self:Populate()
end

--- Creates the power, manual tuning and close controls.
---@realm client
function MENU:BuildControls()
    local specs = {
        { key = "power", callback = function()
            net.Start("marauth.radio.toggle")
            net.SendToServer()
        end },
        { key = "tune", callback = function() self:OpenTuner() end },
        { key = "close", callback = function() marauth.radio:CloseMenu() end },
    }

    for i = 1, #specs do
        local button = self:Add("marauth.radio.button")
        button.DoClick = specs[i].callback
        self.buttons[specs[i].key] = button
    end

    self.buttons.close:SetLabel(marauth.language:Get("radio.menu.close"))
    self.buttons.power:SetTooltip(marauth.language:Get("radio.menu.power.tip"))
    self.buttons.tune:SetTooltip(marauth.language:Get("radio.menu.tune.tip"))
end

--- Rebuilds the presets available to the current character.
---@realm client
function MENU:Populate()
    self.list:Clear()
    self.rows = {}

    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local channels = marauth.radio:GetAvailableChannels(client)
    for i = 1, #channels do
        local row = self.list:Add("marauth.radio.channel")
        row:Dock(TOP)
        row:SetChannel(channels[i], i)
        row.DoClick = function() self:SelectChannel(channels[i]) end
        self.rows[#self.rows + 1] = row
    end

    self:SizeToRows(#channels)
    self:Refresh()
end

--- Tunes a preset while keeping the menu open for server-confirmed selection feedback.
---@realm client
---@param channel table
function MENU:SelectChannel(channel)
    self:CloseTuner()

    net.Start("marauth.radio.frequency")
        net.WriteDouble(channel.frequency)
    net.SendToServer()
end

--- Refreshes labels and the selected preset from replicated state.
---@realm client
function MENU:Refresh()
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local current = marauth.radio:GetFrequency(client)
    for i = 1, #self.rows do
        local row = self.rows[i]
        if ( IsValid(row) ) then
            row:SetSelected(row.channel.frequency == current)
        end
    end

    local bEnabled = marauth.radio:IsEnabled(client)
    self.buttons.power:SetLabel(marauth.language:Get(bEnabled and "radio.menu.power.on" or "radio.menu.power.off"))
    self.buttons.tune:SetLabel(marauth.language:Get("radio.menu.tune", marauth.radio:FormatFrequency(current)))
end

--- Opens a modal custom-frequency prompt with the current value and the allowed band.
---@realm client
---@param value? string Previous input retained after a validation error.
---@param message? string Validation feedback shown above the field.
function MENU:OpenTuner(value, message)
    self:CloseTuner()
    local radio = marauth.radio
    local current = radio:GetFrequency(marauth.client)
    local default = value or ( current != MARAUTH_RADIO_FREQUENCY_NONE and radio:FormatFrequency(current) or "" )
    local description = marauth.language:Get("radio.tuner.description", radio:FormatFrequency(MARAUTH_RADIO_FREQUENCY_MIN), radio:FormatFrequency(MARAUTH_RADIO_FREQUENCY_MAX))
    if ( message ) then
        description = message .. "\n" .. description
    end

    self.prompt = Derma_StringRequest(marauth.language:Get("radio.tuner.title"), description, default,
        function(text)
            if ( IsValid(self) ) then self:SubmitFrequency(text) end
        end,
        nil, marauth.language:Get("radio.tuner.ok"), marauth.language:Get("radio.tuner.cancel"))
end

--- Validates custom input and keeps rejected values available for correction.
---@realm client
---@param text string Frequency entered in the prompt.
function MENU:SubmitFrequency(text)
    if ( !marauth.radio:CanShowBadge() ) then return end

    local value = tonumber(string.Trim(text))
    if ( !value or value != value or value < MARAUTH_RADIO_FREQUENCY_MIN or value > MARAUTH_RADIO_FREQUENCY_MAX ) then
        self:OpenTuner(text, marauth.language:Get("radio.tuner.range"))
        return
    end

    local frequency = marauth.radio:NormalizeFrequency(value)
    if ( !marauth.radio:CanUseFrequency(marauth.client, frequency) ) then
        self:OpenTuner(text, marauth.language:Get("radio.tuner.access"))
        return
    end

    net.Start("marauth.radio.frequency")
        net.WriteDouble(frequency)
    net.SendToServer()

    self:CloseTuner()
end

--- Dismisses the custom-frequency prompt without changing the radio.
---@realm client
function MENU:CloseTuner()
    if ( IsValid(self.prompt) ) then
        self.prompt:Remove()
    end

    self.prompt = nil
end

function MENU:OnRemove()
    self:CloseTuner()
end

--- Fits the controls and a scrolling channel list above the HUD badge.
---@realm client
---@param rows number
function MENU:SizeToRows(rows)
    local metrics = marauth.radio.metrics
    local rowHeight = math.max(metrics.row, ScreenScale(11))
    self.rowHeight = rowHeight
    local controls = 3
    local padding = metrics.padding
    local available = math.max(rowHeight, ScrH() - metrics.bottomMargin - padding * 4 - controls * rowHeight)
    self.listHeight = math.min(math.max(rows, 1) * rowHeight, metrics.listMax, available)
    local height = controls * rowHeight + self.listHeight + padding * 3
    local width = math.min(metrics.panelWidth, ScrW() - padding * 2)
    self:SetSize(width, height)
    self:SetPos(math.Clamp(ScrW() - width - metrics.marginX, padding, ScrW() - width - padding), math.max(padding, ScrH() - height - metrics.bottomMargin))
    self:InvalidateLayout()
end

function MENU:PerformLayout(width, height)
    local padding = marauth.radio.metrics.padding
    local innerWidth = width - padding * 2
    local rowHeight = self.rowHeight
    self.buttons.power:SetPos(padding, padding)
    self.buttons.power:SetSize(innerWidth, rowHeight)
    self.buttons.tune:SetPos(padding, padding + rowHeight)
    self.buttons.tune:SetSize(innerWidth, rowHeight)
    local listTop = padding + rowHeight * 2
    self.list:SetPos(padding, listTop + padding)
    self.list:SetSize(innerWidth, self.listHeight)

    for i = 1, #self.rows do
        self.rows[i]:SetTall(rowHeight)
    end

    self.buttons.close:SetPos(padding, height - padding - rowHeight)
    self.buttons.close:SetSize(innerWidth, rowHeight)
end

function MENU:Paint(width, height)
    local radio = marauth.radio
    marauth.render.Draw(0, 0, 0, width, height, radio:Tint(MARAUTH_COLOR_BLACK, 235))
    marauth.render.DrawOutlined(0, 0, 0, width, height, radio:White(40), 1)
    if ( #self.rows > 0 ) then return end

    local _, listY = self.list:GetPos()
    draw.SimpleText(marauth.language:Get("radio.menu.empty"), "marauth.radio.entry", width * 0.5, listY + self.rowHeight * 0.5, radio:White(180), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.radio.menu", MENU, "EditablePanel")

--- Opens the frequency menu from the HUD badge or equipped item.
---@realm client
function marauth.radio:OpenMenu()
    if ( IsValid(self.menu) ) then return end
    if ( !self:CanShowBadge() ) then return end

    self.menu = vgui.Create("marauth.radio.menu")
    self:PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
end

--- Closes the frequency menu if it is up.
---@realm client
function marauth.radio:CloseMenu()
    if ( !IsValid(self.menu) ) then return end

    self.menu:Remove()
    self.menu = nil
end

--- Opens the menu, or dismisses it when it is already up.
---@realm client
function marauth.radio:ToggleMenu()
    if ( IsValid(self.menu) ) then
        self:CloseMenu()
        return
    end

    self:OpenMenu()
end

--- Re-reads state into the open menu, if any.
---@realm client
function marauth.radio:RefreshMenu()
    if ( !IsValid(self.menu) ) then return end

    self.menu:Refresh()
end

-- The power state and the tuned frequency both arrive as stored character vars, so refreshing on the sync keeps the readout, the marked preset and the power button honest without rebuilding the list.
hook.Add("CharacterStoredSyncVarChanged", "marauth.radio.menuRefresh", function(character, key)
    if ( key != MARAUTH_RADIO_KEY_ENABLED and key != MARAUTH_RADIO_KEY_FREQUENCY ) then return end

    marauth.radio:RefreshMenu()
end)

-- Escape dismisses the menu instead of raising the game menu, the way a popup panel is expected to behave.
hook.Add("OnPauseMenuShow", "marauth.radio.menuEscape", function()
    if ( !IsValid(marauth.radio.menu) ) then return end

    if ( IsValid(marauth.radio.menu.prompt) ) then
        marauth.radio.menu:CloseTuner()
    else
        marauth.radio:CloseMenu()
    end

    return false
end)
