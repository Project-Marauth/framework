DEFINE_BASECLASS("DButton")

--- Base button panel (`marauth.button.base`): a `DButton` with uppercased text, hover/click sounds, content padding, and a cached hover animation fraction that subclasses paint against.
---@class marauth.button.base : DButton
local PANEL = {}

AccessorFunc(PANEL, "bSelected", "Selected", FORCE_BOOL)
AccessorFunc(PANEL, "fHoverFrac", "HoverFrac", FORCE_NUMBER)
AccessorFunc(PANEL, "sHoverSound", "HoverSound", FORCE_STRING)
AccessorFunc(PANEL, "sClickSound", "ClickSound", FORCE_STRING)
AccessorFunc(PANEL, "iContentXPadding", "ContentXPadding", FORCE_NUMBER)
AccessorFunc(PANEL, "iContentYPadding", "ContentYPadding", FORCE_NUMBER)

--- Initialises the button with the framework's default text colour, font, centred alignment, hover/click sounds, and content padding.
---@realm client
function PANEL:Init()
    self:SetTextColor(MARAUTH_COLOR_WHITE)
    self:SetFont("marauth.text")
    self:SetContentAlignment(5)

    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
    self:SetContentXPadding(16)
    self:SetContentYPadding(8)
end

--- Sets the button label, forcing it to uppercase, then resizes the button to fit the new content.
---@realm client
---@param text string The label text (will be uppercased).
---@param upper? boolean Unused; retained for signature compatibility.
function PANEL:SetText(text, upper)
    BaseClass.SetText(self, marauth.typography.Upper(marauth.language:Translate(text)))

    self:SizeToContents()
end

--- Resizes the button to its content size plus the configured X and Y padding (each run through `ScreenScale`). Padding defaults to zero rather than being assumed set: a subclass is free to replace `Init` outright, and one that does would otherwise reach `ScreenScale` with nil.
---@realm client
function PANEL:SizeToContents()
    local width, height = BaseClass.GetContentSize(self)
    self:SetSize(width + ScreenScale(self:GetContentXPadding() or 0), height + ScreenScale(self:GetContentYPadding() or 0))
end

--- Plays `sound` through the local player, ignoring the call when the button has no sound of that kind set. Subclasses that replace `Init` never get the defaults, and a button that makes no noise is the intended outcome there rather than an error on every hover.
---@realm client
---@param sound string|nil Sound path to play.
---@param volume number Playback volume in [0, 1].
function PANEL:PlayInterfaceSound(sound, volume)
    if ( !isstring(sound) or sound == "" ) then return end

    marauth.client:EmitSound(sound, 75, 100, volume, CHAN_STATIC)
end

--- Plays the hover sound at full volume when the cursor enters the button.
---@realm client
function PANEL:OnCursorEntered()
    self:PlayInterfaceSound(self:GetHoverSound(), 1)
end

--- Plays the hover sound at low volume when the cursor leaves the button.
---@realm client
function PANEL:OnCursorExited()
    self:PlayInterfaceSound(self:GetHoverSound(), 0.1)
end

--- Plays the click sound and dispatches to `DoClick`, `DoRightClick`, or `DoMiddleClick` based on the mouse button pressed.
---@realm client
---@param code number The mouse button code (MOUSE_LEFT, MOUSE_RIGHT, or MOUSE_MIDDLE).
function PANEL:OnMousePressed(code)
    self:PlayInterfaceSound(self:GetClickSound(), 1)

    if ( code == MOUSE_LEFT ) then
        if ( self.DoClick ) then
            self:DoClick()
        end
    elseif ( code == MOUSE_RIGHT ) then
        if ( self.DoRightClick ) then
            self:DoRightClick()
        end
    elseif ( code == MOUSE_MIDDLE ) then
        if ( self.DoMiddleClick ) then
            self:DoMiddleClick()
        end
    end
end

--- Advances the cached hover animation fraction toward 1 while the panel is hovered or selected and toward 0 otherwise. Subclasses call this once per frame at the top of their Paint and Lerp visuals against the returned value.
---@realm client
---@return number Hover fraction in [0, 1].
function PANEL:UpdateHoverFrac()
    local speed = FrameTime() * 10
    self.fHoverFrac = math.Approach(self.fHoverFrac or 0, ( self:IsHovered() or self:GetSelected() ) and 1 or 0, speed)

    return self.fHoverFrac
end

vgui.Register("marauth.button.base", PANEL, "DButton")
