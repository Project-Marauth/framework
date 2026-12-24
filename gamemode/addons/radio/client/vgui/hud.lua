---@class marauth.radio
--- The equipped radio's persistent bottom-right badge; holding the radio menu key enables its cursor and click interaction.
---@realm client

-- Approach rates, all multiplied by the `animationSpeed` option and collapsed to a snap when animations are off.
local FADE_SPEED = 9
local HOVER_SPEED = 12
local STATE_SPEED = 8

-- Below this the exit animation is finished and the panel is torn down.
local FADE_EPSILON = 0.01

---@class marauth.radio.badge : Panel
local PANEL = {}

function PANEL:Init()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:SetCursor("hand")

    self.bOpen = true
    self.alpha = 0
    self.hoverFrac = 0
    self.stateFrac = 0

    marauth.radio:StampReveal(self, 0)
    self:Reposition()
end

--- Sizes the badge and parks it in the bottom-right at the configured offset. Kept out of `PerformLayout` because sizing a panel from inside its own layout pass re-enters it.
---@realm client
function PANEL:Reposition()
    local metrics = marauth.radio.metrics
    local width = metrics.labelWidth + metrics.labelGap + metrics.badge

    self:SetSize(width, metrics.badge)
    self:SetPos(ScrW() - width - metrics.marginX, ScrH() - metrics.badge - metrics.marginY)
end

--- Starts the exit animation. The panel lingers until it has faded out, so the badge is never cut off mid-frame.
---@realm client
function PANEL:Close()
    self.bOpen = false
end

--- Toggles the frequency menu when the badge is clicked.
---@realm client
---@param code number Mouse button code.
function PANEL:OnMousePressed(code)
    if ( code and code != MOUSE_LEFT ) then return end
    if ( !marauth.radio:CanClickBadge() ) then return end

    marauth.radio:ToggleMenu()
end

--- Eases the fade, hover and power fractions, and tears the panel down once a closing badge has faded out.
---@realm client
function PANEL:Think()
    marauth.radio:RefreshSettings()

    local client = marauth.client
    local bClickable = marauth.radio:CanClickBadge()
    self:SetMouseInputEnabled(bClickable)

    if ( marauth.radio.bBadgeInteractive and !bClickable ) then
        marauth.radio:HideBadge()
    end

    self.alpha = Lerp(marauth.radio:ApproachFrac(FADE_SPEED), self.alpha, self.bOpen and 1 or 0)
    self.hoverFrac = Lerp(marauth.radio:ApproachFrac(HOVER_SPEED), self.hoverFrac, ( bClickable and self:IsHovered() ) and 1 or 0)
    self.stateFrac = Lerp(marauth.radio:ApproachFrac(STATE_SPEED), self.stateFrac, marauth.radio:IsEnabled(client) and 1 or 0)

    if ( !self.bOpen and self.alpha <= FADE_EPSILON ) then
        marauth.radio:ClearBadge(self)
    end
end

--- Resolves the glyph tint and grille fill for the radio's current state: dim when switched off, white when on, and the success green with a full grille while keyed up.
---@realm client
---@return Color color
---@return number level
function PANEL:GetGlyphState()
    local client = marauth.client

    if ( marauth.radio:IsTransmitting(client) ) then return MARAUTH_COLOR_SUCCESS, 1 end
    if ( marauth.radio:IsEnabled(client) ) then return MARAUTH_COLOR_WHITE, 0.34 end

    return MARAUTH_COLOR_GRAY_LIGHT, 0
end

function PANEL:Paint(width, height)
    local client = marauth.client
    if ( !IsValid(client) ) then return end
    if ( client:IsUsingCamera() ) then return end

    local radio = marauth.radio
    local metrics = radio.metrics
    local fade = self.alpha * radio:RevealFrac(self)
    if ( fade <= FADE_EPSILON ) then return end

    local slide = ( 1 - fade ) * metrics.badgeSlide
    local color, level = self:GetGlyphState()
    local badge = metrics.badge
    local centerX = width - badge * 0.5 + slide
    local centerY = height * 0.5

    local disc = badge * ( 1 + 0.06 * self.hoverFrac )
    marauth.voicePanel:DrawBadge({ alpha = fade * ( 0.75 + 0.25 * self.hoverFrac ), volume = level }, centerX, centerY, disc)

    local glyph = badge * 0.56
    radio:DrawGlyph(centerX - glyph * 0.5, centerY - glyph * 0.5, glyph, radio:Tint(color, 255 * fade), level)

    local label = radio:FormatFrequency(radio:GetFrequency(client))
    local labelAlpha = 255 * ( 0.45 + 0.55 * self.stateFrac ) * fade
    local labelX = width - badge - metrics.labelGap + slide

    draw.SimpleText(label, "marauth.radio.badge", labelX + 1, centerY + 1, radio:Tint(MARAUTH_COLOR_BLACK, labelAlpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    draw.SimpleText(label, "marauth.radio.badge", labelX, centerY, radio:Tint(color, labelAlpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.radio.badge", PANEL, "Panel")

-- ---------------------------------------------------------------------------
-- Badge state
-- ---------------------------------------------------------------------------

--- Whether the badge may be raised: the addon is switched on, the player is alive, they are carrying a radio, and they are not using a camera.
---@realm client
---@return boolean
function marauth.radio:CanShowBadge()
    self:RefreshSettings()

    if ( !self.settings.bEnabled ) then return false end

    local client = marauth.client
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( client:IsUsingCamera() ) then return false end

    return self:HasRadio(client)
end

--- Creates the persistent badge without taking mouse input or opening a cursor.
---@realm client
function marauth.radio:EnsureBadge()
    if ( IsValid(self.badge) ) then return end

    self.badge = vgui.Create("marauth.radio.badge")
end

--- Returns whether the radio key is still held after badge interaction was requested.
---@realm client
---@return boolean
function marauth.radio:CanClickBadge()
    if ( !self.bBadgeInteractive ) then return false end

    local key = tonumber(marauth.option:Get("radio.key", KEY_C)) or KEY_C

    return key > 0 and input.IsKeyDown(key)
end

--- Enables clicking the persistent badge while the radio menu key is held.
---@realm client
function marauth.radio:ShowBadge()
    if ( !self:CanShowBadge() ) then return end

    self:EnsureBadge()
    self:ParentBadge()
    self.bBadgeInteractive = true
    self.badge:SetMouseInputEnabled(true)
    self:EnableClicker()
end

--- Lifts the badge into the context menu while that menu is open, and back onto the screen once it closes. Both open on the same key by default, and the context menu covers the whole screen, so a badge left underneath it could not be clicked.
---@realm client
function marauth.radio:ParentBadge()
    if ( !IsValid(self.badge) ) then return end

    local parent = vgui.GetWorldPanel()
    if ( IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() ) then
        parent = g_ContextMenu
    end

    if ( self.badge:GetParent() == parent ) then return end

    self.badge:SetParent(parent)
    self.badge:MoveToFront()
end

--- Releases badge input and its cursor while leaving the icon visible.
---@realm client
function marauth.radio:HideBadge()
    self.bBadgeInteractive = false
    self:DisableClicker()
    if ( !IsValid(self.badge) ) then return end

    self.badge:SetMouseInputEnabled(false)
end

--- Removes a badge panel that has finished fading out, unless a newer one has already replaced it.
---@realm client
---@param panel Panel The panel asking to be torn down.
function marauth.radio:ClearBadge(panel)
    if ( IsValid(panel) ) then
        panel:Remove()
    end

    if ( self.badge != panel ) then return end

    self.badge = nil
end

--- Lifts a cursor so the badge can be clicked, but only when nothing else has already put one up: the chatbox and the F1 menu own the clicker while they are open, and stamping over them would strand their cursor when the radio key is released.
---@realm client
function marauth.radio:EnableClicker()
    if ( self.bClickerOwned ) then return end
    if ( vgui.CursorVisible() ) then return end

    self.bClickerOwned = true
    gui.EnableScreenClicker(true)
end

--- Drops the cursor, if this addon is the one that lifted it.
---@realm client
function marauth.radio:DisableClicker()
    if ( !self.bClickerOwned ) then return end

    self.bClickerOwned = false
    gui.EnableScreenClicker(false)
end

--- Tears the whole interface down at once. Used when the radio leaves the player's hands, or they die, mid-interaction.
---@realm client
function marauth.radio:CloseInterface()
    self:HideBadge()
    self:CloseMenu()
    self:ClearBadge(self.badge)
end

local NEXT_CHECK_INTERVAL = 0.25

--- Keeps an equipped radio visible and removes all radio UI when it becomes unavailable.
---@realm client
function marauth.radio:UpdateInterface()
    local now = CurTime()
    if ( ( self.nextInterfaceCheck or 0 ) > now ) then return end

    self.nextInterfaceCheck = now + NEXT_CHECK_INTERVAL

    if ( !self:CanShowBadge() ) then
        self:CloseInterface()
        return
    end

    self:EnsureBadge()
end

hook.Add("Think", "marauth.radio.interfaceGuard", function()
    marauth.radio:UpdateInterface()
end)

hook.Add("OnScreenSizeChanged", "marauth.radio.badgeResize", function()
    if ( !IsValid(marauth.radio.badge) ) then return end

    marauth.radio:RefreshSettings()
    marauth.radio.badge:Reposition()
end)
