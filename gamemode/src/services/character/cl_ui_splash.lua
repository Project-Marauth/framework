--- The main menu's landing screen (`marauth.main.splash`), the original splash: the schema's title art in the middle of the screen over a single PLAY button, and nothing else. PLAY hands off to whichever screen suits the player, the creator when they own no characters and the selection screen otherwise, where everything else lives. Opened mid-session the button reads RESUME and closes the menu. Enter presses it; leaving the server stays in the pause menu, where it already is.
---@realm client

local kit = marauth.kit

-- Width the title art is drawn at, as a fraction of the screen, before the cap in `ScreenScale` units below applies.
local TITLE_FRACTION = 0.38
local TITLE_MAX_UNITS = 260

-- Natural size of the title art, which only sets its aspect ratio.
local TITLE_WIDTH = 2167
local TITLE_HEIGHT = 726

---@class marauth.main.splash : EditablePanel
local PANEL = {}

-- The opening, in seconds from the screen appearing: a held beat on the bare scene, the title pulling into focus as faint echoes of it close in from either side, a hairline drawing out under it, then the button rising in. Played in full the first time the menu shows it and at `REPLAY_SPEED` times the speed after that, so stepping back from the selection screen does not make the player sit through it again.
local INTRO_HOLD = 0.7
local INTRO_TITLE = 1.6
local INTRO_RULE_AT = 2.1
local INTRO_RULE = 0.7
local INTRO_BUTTON_AT = 2.7
local INTRO_BUTTON = 0.6
local REPLAY_SPEED = 3

-- How far the title's echoes start from it, as a fraction of its width, and how many of them close in from each side.
local ECHO_SPREAD = 0.035
local ECHO_COUNT = 3

-- Seconds the title and button take to leave after PLAY is pressed, before the next screen is asked for, and how much larger the title grows as it goes, as if the camera were passing through it.
local LEAVE_TIME = 0.6
local LEAVE_GROWTH = 0.18

--- How far through a stretch of the opening the clock is, eased, in [0, 1].
---@realm client
---@param time number Seconds since the opening began.
---@param from number When the stretch starts.
---@param length number How long it lasts.
---@return number frac
local function stage(time, from, length)
    return kit.Ease(math.Clamp(( time - from ) / length, 0, 1))
end

function PANEL:Init()
    local root = marauth.ui.main

    self.speed = ( IsValid(root) and root.bSplashSeen ) and REPLAY_SPEED or 1
    self.start = RealTime()

    if ( IsValid(root) ) then
        root.bSplashSeen = true
    end

    self.play = vgui.Create("marauth.kit.action", self)
    self.play:SetTall(ScreenScale(13))
    self.play:SetAlpha(0)
    self.play:SetMouseInputEnabled(false)
    self.play:SetCallback(function() self:OnPlay() end)

    self:BuildOptions()
end

--- Labels the button for the player's state: RESUME while a character is being played, PLAY otherwise. Called on open and whenever the character list changes underneath the screen.
---@realm client
function PANEL:BuildOptions()
    self.bActive = istable(marauth.client:GetCharacter())
    self.play:SetAction(marauth.language:Get(self.bActive and "character.action.resume" or "character.action.play"))
    self:InvalidateLayout()
end

--- Seconds into the opening, scaled by the replay speed.
---@realm client
---@return number time
function PANEL:GetIntroTime()
    return ( RealTime() - self.start ) * self.speed
end

--- True once the button has risen in far enough to be pressed.
---@realm client
---@return boolean
function PANEL:IsReady()
    return !self.leaveStart and self:GetIntroTime() >= INTRO_BUTTON_AT + INTRO_BUTTON * 0.5
end

--- Sends the title and button away, the title growing past the camera as its echoes fan back out and the hairline draws back in, then resumes the character being played or hands off to the menu root, which picks the creator or the selection screen. Ignored until the opening has brought the button in.
---@realm client
function PANEL:OnPlay()
    if ( !self:IsReady() ) then return end

    self.leaveStart = RealTime()
    self.play:SetMouseInputEnabled(false)

    timer.Simple(LEAVE_TIME, function()
        if ( !IsValid(self) ) then return end

        local root = self:GetParent()
        if ( !IsValid(root) ) then return end

        if ( self.bActive and root.Close ) then
            root:Close()
            return
        end

        if ( !root.ShowAfterSplash ) then return end

        root:ShowAfterSplash()
    end)
end

--- Keyboard handling forwarded by the menu root: Enter or Space presses the button once it is in.
---@realm client
---@param key number The key code pressed.
---@return boolean bHandled
function PANEL:OnMenuKey(key)
    if ( key != KEY_ENTER and key != KEY_PAD_ENTER and key != KEY_SPACE ) then return false end
    if ( !self:IsReady() ) then return true end

    self.play:PlayInterfaceSound(self.play:GetClickSound(), 1)
    self:OnPlay()

    return true
end

--- Advances the opening and the leave: the button rises in on its cue, takes input once it is mostly in, and sinks away as the title leaves.
---@realm client
function PANEL:Think()
    if ( !self.buttonY ) then return end

    local time = self:GetIntroTime()
    local button = stage(time, INTRO_BUTTON_AT, INTRO_BUTTON)

    self.leave = self.leaveStart and kit.Ease(math.Clamp(( RealTime() - self.leaveStart ) / LEAVE_TIME, 0, 1)) or 0

    self.play:SetAlpha(255 * button * ( 1 - self.leave ))
    self.play:SetY(self.buttonY + math.floor(( 1 - button ) * ScreenScale(5) + self.leave * ScreenScale(5)))

    if ( !self.leaveStart and !self.play:IsMouseInputEnabled() and self:IsReady() ) then
        self.play:SetMouseInputEnabled(true)
    end
end

--- Centres the title art just above the middle of the screen and the button under it.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    local titleWide = math.min(width * TITLE_FRACTION, ScreenScale(TITLE_MAX_UNITS))
    local titleTall = titleWide * TITLE_HEIGHT / TITLE_WIDTH
    local buttonWide = ScreenScale(56)

    self.titleRect = { math.floor(( width - titleWide ) / 2), math.floor(height / 2 - titleTall - ScreenScale(4)), titleWide, titleTall }
    self.buttonY = math.floor(height / 2 + ScreenScale(16))

    self.play:SetWide(buttonWide)
    self.play:SetPos(math.floor(( width - buttonWide ) / 2), self.buttonY)
end

--- Draws the opening: the shade pool gathering, the title pulling into focus as widened echoes of it close in and fade, a slow drift once it has settled, and the hairline drawing out under it. Leaving plays it back the other way and further: the title grows as it fades, its echoes fan out past where they started and the hairline draws back to its middle. Every layer is the whole title art scaled about its centre, so the transparent image never shows a hard edge.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local rect = self.titleRect
    if ( !rect ) then return end

    local time = self:GetIntroTime()
    local leave = self.leave or 0
    local fade = 1 - leave
    local pool = stage(time, 0, INTRO_HOLD + INTRO_TITLE * 0.5)
    local focus = stage(time, INTRO_HOLD, INTRO_TITLE)
    local rule = stage(time, INTRO_RULE_AT, INTRO_RULE)
    local settled = stage(time, INTRO_HOLD + INTRO_TITLE, 1.2)
    local drift = math.sin(RealTime() * 0.6) * ScreenScale(0.6) * settled
    local wide, tall = rect[3], rect[4]
    local cx = rect[1] + wide / 2
    local y = rect[2] + drift

    marauth.render.DrawMaterial(0, width / 2 - wide, y - tall * 2, wide * 2, tall * 6, ColorAlpha(MARAUTH_COLOR_BLACK, 140 * pool * fade), MARAUTH_MATERIAL_GRADIENT_RADIAL)

    if ( focus > 0.001 ) then
        local spread = ( 1 - focus ) + leave * 2

        for i = ECHO_COUNT, 1, -1 do
            local scale = 1 + ECHO_SPREAD * i * spread
            local echoWide = wide * scale
            local echoAlpha = 70 * math.max(math.sin(focus * math.pi), math.sin(leave * math.pi) * 0.8) / i * fade

            if ( echoAlpha > 0.5 ) then
                marauth.render.DrawMaterial(0, cx - echoWide / 2, y, echoWide, tall, ColorAlpha(MARAUTH_COLOR_WHITE, echoAlpha), MARAUTH_MATERIAL_TITLE)
            end
        end

        local scale = 1 + 0.02 * ( 1 - focus ) + LEAVE_GROWTH * leave

        marauth.render.DrawMaterial(0, cx - wide * scale / 2, y - tall * ( scale - 1 ) / 2, wide * scale, tall * scale, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * focus * fade), MARAUTH_MATERIAL_TITLE)
    end

    if ( rule <= 0.001 ) then return end

    local ruleWide = ScreenScale(70) * rule * ( 1 - leave )

    marauth.render.DrawMaterial(0, cx - ruleWide / 2, y + tall + ScreenScale(9), ruleWide, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 90 * fade), MARAUTH_MATERIAL_GRADIENT_HORIZONTAL)
end

vgui.Register("marauth.main.splash", PANEL, "EditablePanel")

--- Relabels the button when the character list changes while the landing screen is open.
---@realm client
local function refreshLanding()
    local root = marauth.ui.main
    if ( !IsValid(root) or !IsValid(root.splash) ) then return end

    root.splash:BuildOptions()
end

hook.Add("OnCharactersRestored", "marauth.main.splash", refreshLanding)
hook.Add("OnCharacterCreated", "marauth.main.splash", refreshLanding)
hook.Add("OnCharacterDeleted", "marauth.main.splash", refreshLanding)
hook.Add("OnCharacterLimitChanged", "marauth.main.splash", refreshLanding)
