local PANEL = {}
local pendingResults = {}

local FREE_LOOK_SENSITIVITY = 0.06
local FREE_LOOK_PITCH_RATIO = 2 / 3
local FREE_LOOK_RECENTER_RATE = 8
local CURSOR_SNAP_WINDOW = 0.75
local SOUND_HOVER = "ui/buttonrollover.wav"
local SOUND_CHOOSE = "ui/buttonclickrelease.wav"

--- Translates each line of a server text on its own, since a result may carry one phrase per line joined by newlines.
---@param text any Text, possibly several phrase references separated by newlines.
---@return any translated
local function translateLines(text)
    if ( !isstring(text) ) then return text end

    local lines = string.Explode("\n", text, false)
    for i = 1, #lines do
        lines[i] = marauth.language:Translate(lines[i])
    end

    return table.concat(lines, "\n")
end

--- Creates a borderless action list beside the target, configured from a snapshot of the player's interaction menu preferences.
function PANEL:Init()
    self.preferences = marauth.entityMenu:GetPreferences()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self.openedAt = RealTime()
    self.focus = 0
    self.bubble = self:Add("DPanel")
    self.bubble.menu = self
    self.bubble.Paint = self.PaintBubble
    self.bubble.OnMousePressed = self.BubbleMousePressed
    self.bubble:SetAlpha(255 * self.preferences.opacity)
    self.content = self.bubble:Add("DScrollPanel")
    self:LayoutCallout(true)
    self:MakePopup()
    self:SetKeyboardInputEnabled(false)
    self:FadeIn(self, 0.18)
end

--- Scales a base pixel size by the player's menu scale.
---@param value number Size at a menu scale of 1.
---@return number
function PANEL:Scale(value)
    return value * self.preferences.scale
end

--- Fades a control in, or shows it at once when the player has turned menu animations off.
---@param control Panel Control to reveal.
---@param duration number Fade length in seconds.
function PANEL:FadeIn(control, duration)
    if ( !self.preferences.animations ) then
        control:SetAlpha(255)
        return
    end

    control:SetAlpha(0)
    control:AlphaTo(255, duration)
end

--- Plays an interface sound when the player has turned menu sounds on.
---@param path string Sound path.
function PANEL:PlaySound(path)
    if ( self.preferences.sounds ) then surface.PlaySound(path) end
end

--- Binds the callout to one server-issued interaction session.
function PANEL:SetSession(target, token, characterID, targetCharacterID, choices)
    self.target = target
    self.token = token
    self.characterID = characterID
    self.targetCharacterID = targetCharacterID
    self.choices = choices
    self.standingEyeHeight = nil
    self.standingCenterHeight = nil
    self.title = marauth.language:Translate(marauth.entityMenu:GetTitle(LocalPlayer(), target))
    self:ShowActions()
    self:LayoutCallout(true)

    if ( self.preferences.cursorSnap ) then
        self.cursorSnap = {expires = RealTime() + CURSOR_SNAP_WINDOW / self.preferences.cameraSpeed}
    end
end

--- Measures the action flow without rebuilding unchanged pages.
function PANEL:LayoutCallout(bImmediate)
    local viewportWidth, viewportHeight = ScrW(), ScrH()
    if ( !self.bLayoutDirty and self.viewportWidth == viewportWidth and self.viewportHeight == viewportHeight ) then
        self:UpdateAnchor(bImmediate)
        return
    end

    self.bLayoutDirty = false
    self.viewportWidth, self.viewportHeight = viewportWidth, viewportHeight
    self:SetSize(viewportWidth, viewportHeight)
    local width = math.min(self:Scale(320), viewportWidth * 0.4)
    self.content:SetWide(width)
    self.content:GetCanvas():SetWide(width)
    local contentHeight = 0
    for _, child in ipairs(self.content:GetCanvas():GetChildren()) do
        child:SetWide(width)

        if ( child.bCommand ) then
            child.labelLines = marauth.tooltip:Wrap(child.label, "marauth.entity_menu.command", width - self:Scale(56))
            child:SetTall(self:Scale(48) + math.max(0, #child.labelLines - 1) * draw.GetFontHeight("marauth.entity_menu.command"))
        end

        child:InvalidateLayout(true)
        local _, top, _, bottom = child:GetDockMargin()
        contentHeight = contentHeight + child:GetTall() + top + bottom
    end

    local contentViewportHeight = math.min(math.max(contentHeight, ScreenScale(16)), viewportHeight * 0.65)
    self.calloutWidth = width
    self.calloutHeight = contentViewportHeight
    self.groupWidth = width
    self.groupHeight = self.calloutHeight
    self.bubble:SetSize(width, self.calloutHeight)
    self.content:SetPos(0, 0)
    self.content:SetSize(width, contentViewportHeight)
    self.content:GetCanvas():SetTall(contentHeight)
    self:UpdateAnchor(bImmediate)
end

--- Returns a player target's eyes and body centre as they are when standing: each sits at the tallest height seen above the feet since the session began, so ducking in and out cannot bounce the action list or the camera.
---@return Vector eyes
---@return Vector center
function PANEL:GetStandingPoints()
    local target = self.target
    local origin = target:GetPos()

    self.standingEyeHeight = math.max(self.standingEyeHeight or 0, target:EyePos().z - origin.z)
    self.standingCenterHeight = math.max(self.standingCenterHeight or 0, target:WorldSpaceCenter().z - origin.z)

    return origin + Vector(0, 0, self.standingEyeHeight), origin + Vector(0, 0, self.standingCenterHeight)
end

--- Resolves where the action list wants its top-left corner for the player's chosen menu position, kept inside the viewport, or nil while a followed target is off screen.
---@return number|nil x
---@return number|nil y
function PANEL:ResolveAnchor()
    local margin = ScreenScale(8)
    local maxX = ScrW() - self.groupWidth - margin
    local maxY = ScrH() - self.groupHeight - margin
    local placement = self.preferences.position
    if ( placement == "right" ) then
        return math.Clamp(ScrW() * 0.5 + ScreenScale(24), margin, maxX), math.Clamp(ScrH() * 0.5 - self.groupHeight * 0.5, margin, maxY)
    end

    local point = {x = ScrW() * 0.5, y = ScrH() * 0.5}
    if ( placement != "crosshair" ) then
        if ( !IsValid(self.target) ) then return end

        local position = self.target:IsPlayer() and self:GetStandingPoints() or self.target:WorldSpaceCenter()
        point = position:ToScreen()
        if ( !point.visible ) then return end
    end

    return math.Clamp(point.x - ScreenScale(10), margin, maxX), math.Clamp(point.y + ScreenScale(16), margin, maxY)
end

--- Eases the action list toward its anchor and slides it in while the menu gains focus.
function PANEL:UpdateAnchor(bImmediate)
    local x, y = self:ResolveAnchor()
    if ( !x ) then return end

    local fraction = bImmediate and 1 or 1 - math.exp(-FrameTime() * 14)
    self.calloutX = Lerp(fraction, self.calloutX or x, x)
    self.calloutY = Lerp(fraction, self.calloutY or y, y)
    local entrance = self.preferences.animations and ScreenScale(5) * (1 - math.ease.OutCubic(self.focus)) or 0
    self.bubble:SetPos(self.calloutX - entrance, self.calloutY)
end

--- Keeps the cursor on the first action while the camera settles, and lets go for good as soon as the player moves the mouse away from where it was last placed; the first placement ignores where the popup left the cursor.
function PANEL:UpdateCursorSnap()
    local snap = self.cursorSnap
    if ( !snap ) then return end

    local x, y = input.GetCursorPos()
    local bMoved = snap.x != nil and (x != snap.x or y != snap.y)
    if ( bMoved or RealTime() > snap.expires or !self.calloutX or !IsValid(self.selectedAction) ) then
        self.cursorSnap = nil
        return
    end

    snap.x = math.Round(self.calloutX + self:Scale(28))
    snap.y = math.Round(self.calloutY + self.selectedAction:GetTall() * 0.5)
    input.SetCursorPos(snap.x, snap.y)
end

--- Replaces the callout page while preserving the target, session, and camera.
function PANEL:ClearContent()
    for _, control in ipairs(self.content:GetCanvas():GetChildren()) do
        control:SetVisible(false)
        control:SetParent(nil)
        control:Remove()
    end

    self.content:GetVBar():SetScroll(0)
    self.selectedAction = nil
    self.nextReveal = 0
    self.nextControlOrder = 0
    self.bActionList = false
    self.bLayoutDirty = true
    self:SetKeyboardInputEnabled(false)
end

--- Assigns an explicit flow order so native controls cannot reorder confirmation fields.
function PANEL:AddControl(class)
    self.bLayoutDirty = true
    local control = self.content:Add(class)
    control:SetZPos(self.nextControlOrder or 0)
    self.nextControlOrder = (self.nextControlOrder or 0) + 1

    return control
end

--- Adds readable wrapped result or confirmation copy to the shared content flow.
function PANEL:AddBody(text)
    self.bLayoutDirty = true
    local label = self:AddControl("DLabel")
    label:Dock(TOP)
    label:DockMargin(0, 0, 0, self:Scale(ScreenScale(6)))
    label:SetFont("marauth.entity_menu.command")
    label:SetTextColor(MARAUTH_COLOR_WHITE_80)
    label:SetText(translateLines(text))
    label:SetWrap(true)
    label:SetAutoStretchVertical(true)
    self:FadeIn(label, 0.18)

    return label
end

--- Adds a staged reference-style command with an eased focus fill and directional glyph.
function PANEL:AddAction(text, callback, description)
    self.bLayoutDirty = true
    local button = self:AddControl("DButton")
    button:Dock(TOP)
    button:DockMargin(0, 0, 0, self:Scale(16))
    button:SetTall(self:Scale(48))
    button:SetText("")
    button.label = marauth.language:Translate(text)
    button.description = marauth.language:Translate(description)

    if ( self.preferences.descriptions and isstring(button.description) and string.Trim(button.description) != "" ) then
        button:SetTooltip(button.label .. "\n" .. button.description)
    end

    button.bCommand = true
    button.hover = 0
    button.menu = self
    button.actionIndex = self.nextReveal or 0
    if ( !IsValid(self.selectedAction) ) then self.selectedAction = button end
    self.nextReveal = button.actionIndex + 1
    button.openedAt = RealTime()
    button.defaultMousePressed = button.OnMousePressed
    button.OnMousePressed = self.ActionMousePressed
    button.callback = callback
    button.DoClick = self.ActionClicked
    button.Paint = self.PaintAction

    return button
end

--- Runs an action row's callback after the optional choose sound.
function PANEL:ActionClicked()
    self.menu:PlaySound(SOUND_CHOOSE)
    self.callback()
end

--- Moves the highlight to a row, ticking when the player has menu sounds on.
---@param button Panel Action row to highlight.
function PANEL:SelectAction(button)
    if ( self.selectedAction == button ) then return end

    self.selectedAction = button
    self:PlaySound(SOUND_HOVER)
end

--- Dims the world by the player's chosen amount while preserving the subject behind the unboxed interface.
function PANEL:Paint(width, height)
    local alpha = 255 * self.preferences.dim / 100 * self.focus
    if ( alpha <= 0 ) then return end

    marauth.render().Rect(0, 0, width, height):Color(ColorAlpha(MARAUTH_COLOR_BLACK, alpha)):Draw()
end

--- Leaves the action area transparent so only its individual rows are visible.
function PANEL:PaintBubble()
end

--- Draws a command without coupling its layout to action execution.
function PANEL:PaintAction(width, height)
    local menu = self.menu
    if ( self:IsHovered() ) then menu:SelectAction(self) end

    local hoverTarget = menu.selectedAction == self and 1 or 0
    if ( !menu.preferences.animations ) then
        self.hover = hoverTarget
        marauth.entityMenu:PaintCommand(self, width, height, 1)
        return
    end

    self.hover = math.Approach(self.hover, hoverTarget, FrameTime() * 8)
    local reveal = math.ease.OutCubic(math.Clamp((RealTime() - self.openedAt - self.actionIndex * 0.035) / 0.22, 0, 1))
    marauth.entityMenu:PaintCommand(self, width, height, reveal)
end

--- Displays the server-projected actions in one consistent action list.
function PANEL:ShowActions()
    self:ClearContent()
    self.bActionList = true

    for _, choice in ipairs(self.choices or {}) do
        self:AddAction(choice.label, function() self:Choose(choice) end, choice.description)
    end

    if ( #(self.choices or {}) == 0 ) then self:AddBody(marauth.language:Get("entitymenu.noactions")) end
end

--- Allows right-drag framing from an action row without invoking the action.
function PANEL:ActionMousePressed(code)
    if ( code == MOUSE_RIGHT ) then
        self.menu:BeginCameraDrag()
        return
    end

    self.defaultMousePressed(self, code)
end

--- Captures a right-drag for bounded player-to-player camera adjustments, when the player has free look and camera focus on.
function PANEL:BeginCameraDrag()
    if ( self.bClosing or !IsValid(self.target) or !self.target:IsPlayer() ) then return end
    if ( !self.preferences.freeLook or !self.preferences.cameraFocus ) then return end

    self.bCameraDragging = true
    self.dragX, self.dragY = gui.MousePos()
    self:MouseCapture(true)
    self:SetCursor("blank")
end

--- Releases the drag without changing the player's aim angles.
function PANEL:EndCameraDrag()
    if ( !self.bCameraDragging ) then return end

    self.bCameraDragging = false
    self:MouseCapture(false)
    self:SetCursor("arrow")
end

--- Accumulates look offsets while the mouse is captured, scaled, bounded and inverted by the player's free look preferences.
function PANEL:UpdateCameraDrag()
    if ( !self.bCameraDragging ) then
        self:RecenterCamera()
        return
    end

    if ( !input.IsMouseDown(MOUSE_RIGHT) or !system.HasFocus() ) then self:EndCameraDrag() return end

    local preferences = self.preferences
    local sensitivity = FREE_LOOK_SENSITIVITY * preferences.freeLookSensitivity
    local yawRange = preferences.freeLookRange
    local pitchRange = yawRange * FREE_LOOK_PITCH_RATIO
    local pitchDirection = preferences.freeLookInverted and -1 or 1
    local x, y = gui.MousePos()
    self.cameraYaw = math.Clamp((self.cameraYaw or 0) - (x - self.dragX) * sensitivity, -yawRange, yawRange)
    self.cameraPitch = math.Clamp((self.cameraPitch or 0) + (y - self.dragY) * sensitivity * pitchDirection, -pitchRange, pitchRange)
    self.dragX, self.dragY = x, y
end

--- Eases released free look offsets back onto the target when the player has asked for it.
function PANEL:RecenterCamera()
    if ( !self.preferences.freeLookRecenter ) then return end
    if ( !self.cameraYaw and !self.cameraPitch ) then return end

    local fraction = 1 - math.exp(-FrameTime() * FREE_LOOK_RECENTER_RATE)
    self.cameraYaw = Lerp(fraction, self.cameraYaw or 0, 0)
    self.cameraPitch = Lerp(fraction, self.cameraPitch or 0, 0)
end

--- Runs the action's optional client input builder or immediately submits it.
function PANEL:Choose(choice)
    if ( self.bClosing or LocalPlayer():KeyDown(IN_USE) or self.bSubmitted ) then return end

    local definition = marauth.entityMenu.actions[choice.id]
    if ( definition and isfunction(definition.BuildInput) ) then
        definition.BuildInput(self, choice)
        return
    end

    self:Submit(choice.id)
end

--- Displays a group choice list using server-projected ids and labels.
function PANEL:ShowChoices(choice, body)
    self:ClearContent()
    self:AddBody(body or marauth.language:Get("entitymenu.invite", self.title))

    for i = 1, #(choice.data or {}) do
        local group = choice.data[i]
        self:AddAction(group.label, function() self:Submit(choice.id, group.id) end)
    end

    self:AddAction("@entitymenu.back", function() self:ShowActions() end)
end

--- Presents a numeric amount and an explicit confirmation, worded for handing credits to the perceived recipient unless `options` words it for another action: `body` heads the entry, `placeholder` labels it while empty, `default` fills it in, `minimum` and `maximum` bound what Continue accepts, `confirm(amount)` asks the question shown before submitting, and `confirmLabel` names the button that submits.
---@param choice table Server-projected action choice.
---@param options? table Wording and bounds for actions other than a credit transfer.
function PANEL:ShowAmount(choice, options)
    options = options or {}

    self:ClearContent()
    self:AddBody(options.body or marauth.language:Get("entitymenu.transfer.to", self.title))

    local placeholder = marauth.language:Translate(options.placeholder or "@entitymenu.amount")
    local entry = self:AddControl("DTextEntry")
    entry:Dock(TOP)
    entry:SetTall(self:Scale(ScreenScale(22)))
    entry:DockMargin(0, 0, 0, self:Scale(ScreenScale(6)))
    entry:SetFont("marauth.entity_menu.command")
    entry:SetTextColor(MARAUTH_COLOR_WHITE)
    entry:SetCursorColor(MARAUTH_COLOR_WHITE)
    entry:SetHighlightColor(MARAUTH_COLOR_WHITE_30)
    entry.Paint = self.PaintAmountEntry
    entry.placeholder = placeholder
    entry:SetNumeric(true)
    entry:SetPlaceholderText(placeholder)

    if ( options.default != nil ) then
        entry:SetValue(tostring(options.default))
    end

    self:FadeIn(entry, 0.2)
    self:SetKeyboardInputEnabled(true)
    entry:RequestFocus()

    local minimum = options.minimum or 1
    local maximum = options.maximum or 2147483647

    self:AddAction("@entitymenu.continue", function()
        local amount = tonumber(entry:GetValue())
        if ( !amount or amount != amount or amount < minimum or amount > maximum or amount != math.floor(amount) ) then return end

        self:ClearContent()
        self:AddBody(options.confirm and options.confirm(amount) or marauth.language:Get("entitymenu.transfer.confirm", marauth.currency:Format(amount, true), self.title))
        self:AddAction(options.confirmLabel or "@entitymenu.transfer.submit", function() self:Submit(choice.id, amount) end)
        self:AddAction("@entitymenu.back", function() self:ShowAmount(choice, options) end)
    end)

    self:AddAction("@entitymenu.back", function() self:ShowActions() end)
end

--- Keeps numeric input on the same restrained palette as the world action list.
function PANEL:PaintAmountEntry(width, height)
    marauth.render().Rect(0, 0, width, height):Color(MARAUTH_COLOR_BLACK_60):Draw()
    marauth.render().Rect(0, height - 1, width, 1):Color(self:HasFocus() and MARAUTH_COLOR_WHITE_60 or MARAUTH_COLOR_WHITE_20):Draw()
    self:DrawTextEntryText(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_WHITE_30, MARAUTH_COLOR_WHITE)

    if ( self:GetText() == "" and !self:HasFocus() ) then
        draw.SimpleText(self.placeholder or marauth.language:Get("entitymenu.amount"), "marauth.entity_menu.command", ScreenScale(3), height / 2, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

--- Submits exactly once and hides the menu while the camera eases back.
function PANEL:Submit(id, payload)
    if ( self.bSubmitted or self.bClosing or LocalPlayer():KeyDown(IN_USE) ) then return end

    self.bSubmitted = true

    if ( !self.bPreview ) then
        local now = RealTime()
        for token, pending in pairs(pendingResults) do
            if ( pending.expires <= now ) then pendingResults[token] = nil end
        end

        pendingResults[self.token] = {characterID = self.characterID, expires = now + 30}

        net.Start("marauth.entityMenu.execute")
            net.WriteUInt(self.token, 32)
            net.WriteString(id)
            net.WriteType(payload)
        net.SendToServer()
    end

    self.bubble:SetVisible(false)
    self:CloseMenu()
end

--- Replaces actions with a private result without recreating the overlay.
function PANEL:ShowResult(title, text)
    self:ClearContent()
    self:SetKeyboardInputEnabled(false)
    self.title = title
    self:AddBody(title)
    self:AddBody(text)
    self:AddAction("@entitymenu.close", function() self:CloseMenu() end)
end

--- Releases interaction input immediately and eases the callout and camera out together.
function PANEL:CloseMenu()
    if ( self.bClosing ) then return end

    self:EndCameraDrag()
    self.bClosing = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    if ( !self.bPreview and !self.bSubmitted and self.token ) then
        net.Start("marauth.entityMenu.close")
            net.WriteUInt(self.token, 32)
        net.SendToServer()
    end

    if ( self.preferences.animations ) then
        self:AlphaTo(0, 0.2)
    else
        self:SetAlpha(0)
    end
end

--- Closes on a fresh Use press once the press that opened the menu has been let go, when the player has asked for it.
---@param client Player The local player.
---@return boolean bClosed
function PANEL:CheckUseClose(client)
    if ( !self.preferences.closeWithUse ) then return false end

    if ( !client:KeyDown(IN_USE) ) then
        self.bUseReleased = true
        return false
    end

    if ( !self.bUseReleased ) then return false end

    self:CloseMenu()

    return true
end

--- Validates the session before updating the locator, content geometry, and camera input.
function PANEL:Think()
    self.focus = math.Approach(self.focus, self.bClosing and 0 or 1, FrameTime() * 5 * self.preferences.cameraSpeed)
    if ( self.bClosing ) then
        if ( self.focus <= 0 ) then self:Remove() end
        return
    end

    local client = LocalPlayer()
    local character = client:GetCharacter()
    local other = IsValid(self.target) and self.target:IsPlayer() and self.target:GetCharacter()

    if ( self.target and (!istable(character) or character:GetID() != self.characterID or !marauth.entityMenu:CanReach(client, self.target)) ) then
        self:CloseMenu()
        return
    end

    if ( IsValid(self.target) and self.target:IsPlayer() and (!istable(other) or other:GetID() != self.targetCharacterID) ) then
        self:CloseMenu()
        return
    end

    if ( input.IsKeyDown(KEY_ESCAPE) ) then self:CloseMenu() return end
    if ( self:CheckUseClose(client) ) then return end

    self:UpdateCameraDrag()
    self:LayoutCallout()
    self:UpdateCursorSnap()
end

--- Keeps clicks inside the callout from closing the interaction.
function PANEL:BubbleMousePressed(code)
    if ( code == MOUSE_RIGHT ) then self.menu:BeginCameraDrag() end
end

--- Closes on a click outside the action list after use is released.
function PANEL:OnMousePressed(code)
    if ( code == MOUSE_RIGHT ) then self:BeginCameraDrag() return end

    if ( !LocalPlayer():KeyDown(IN_USE) ) then self:CloseMenu() end
end

--- Ends captured camera input as soon as the right button is released.
function PANEL:OnMouseReleased(code)
    if ( code == MOUSE_RIGHT ) then self:EndCameraDrag() end
end

--- Releases input and session references even when an external reload removes the callout.
function PANEL:OnRemove()
    self:EndCameraDrag()
    if ( !self.bPreview and !self.bClosing and self.token ) then
        net.Start("marauth.entityMenu.close")
            net.WriteUInt(self.token, 32)
        net.SendToServer()
    end
    if ( marauth.entityMenu.panel == self ) then marauth.entityMenu.panel = nil end
end

vgui.Register("marauth.entity_menu", PANEL, "EditablePanel")

net.Receive("marauth.entityMenu.open", function()
    local target = net.ReadEntity()
    local token = net.ReadUInt(32)
    local characterID = net.ReadUInt(32)
    local targetCharacterID = net.ReadUInt(32)
    local choices = net.ReadTable(true)

    if ( !IsValid(target) or !istable(choices) ) then return end

    if ( IsValid(marauth.entityMenu.panel) ) then marauth.entityMenu.panel:Remove() end

    local panel = vgui.Create("marauth.entity_menu")
    marauth.entityMenu.panel = panel
    panel:SetSession(target, token, characterID, targetCharacterID, choices)
end)

net.Receive("marauth.entityMenu.close", function()
    if ( IsValid(marauth.entityMenu.panel) ) then marauth.entityMenu.panel:CloseMenu() end
end)

net.Receive("marauth.entityMenu.result", function()
    local title = net.ReadString()

    local text
    if ( net.ReadBool() ) then
        text = net.ReadString()
    end

    local token
    if ( net.ReadBool() ) then
        token = net.ReadUInt(32)
    end

    local pending = pendingResults[token]
    if ( pending ) then
        pendingResults[token] = nil
        local character = LocalPlayer():GetCharacter()
        if ( pending.expires > RealTime() and istable(character) and character:GetID() == pending.characterID ) then
            marauth.notifications:Add(marauth.language:Get("entitymenu.result.line", translateLines(title), translateLines(text)), 8, MARAUTH_TYPE_NOTICE)
        end

        return
    end

    local panel = marauth.entityMenu.panel
    if ( IsValid(panel) and !panel.bClosing and (token == nil or token == panel.token) ) then panel:ShowResult(title, text) end
end)
