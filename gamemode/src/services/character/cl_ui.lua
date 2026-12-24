--- Root main-menu panel (`marauth.main`): fills the screen over the live scene camera, hosts one page at a time (the landing screen, character selection, the creator), plays the menu music and owns the fade into the game. Pages cross-fade and slide toward the side the new page sits on, damped per frame like the F1 menu's pages. Keys go to the open page through `OnMenuKey`, and Escape steps back on every page but the landing screen, where it still opens the pause menu.
---@class marauth.main : EditablePanel
local PANEL = {}

local kit = marauth.kit

-- Duration of the fade to black (and the matching music fade) when leaving the menu.
local FADE_OUT_TIME = 1
-- How long the screen stays fully black between the menu being removed and the reveal starting.
local FADE_HOLD_TIME = 1
-- Duration of the black lifting to reveal the game once the menu is gone; matches the ScreenFade the menu teardown previously used.
local FADE_IN_TIME = 4

-- Order of the pages from front to back, which decides the side a page slides in from.
local PAGE_RANK = {
    ["marauth.main.splash"] = 1,
    ["marauth.main.select"] = 2,
    ["marauth.main.create"] = 3,
}

-- The root field each page class is kept under, for callers that reach a page through the root.
local PAGE_FIELD = {
    ["marauth.main.splash"] = "splash",
    ["marauth.main.select"] = "select",
    ["marauth.main.create"] = "create",
}

-- How far, in `ScreenScale` units, a page slides while it cross-fades.
local PAGE_SLIDE = 10

-- Seconds a request may wait on the server before the loading line shows, so a quick answer never flashes it.
local BUSY_GRACE = 0.2

-- Seconds the menu waits on an unanswered request before it gives control back to the player.
local BUSY_TIMEOUT = 30

-- How far the open page dims while the menu waits on the server.
local BUSY_DIM = 0.75

--- Initialises the panel, registering it as the singleton main menu and starting the landing screen and looping music.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.main) ) then
        marauth.ui.main:Remove()
    end

    marauth.ui.main = self

    self.leaving = {}
    self.busyFrac = 0

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:SetZPos(-32768)
    self:MakePopup()

    self:ShowSplash()

    self:PlayMusic(function(channel)
        if ( IsValid(channel) ) then
            channel:EnableLooping(true)
        end
    end)
end

--- Follows a resolution change, since the menu sizes itself to the screen.
---@realm client
function PANEL:OnScreenSizeChanged()
    self:SetSize(ScrW(), ScrH())
end

--- Opens whichever screen suits the player's character list: the creator when they own none, otherwise the selection screen. A list that has not been networked yet falls through to selection, which waits for it.
---@realm client
function PANEL:ShowAfterSplash()
    if ( marauth.character:HasCharacterList() and marauth.client:GetCharacters()[1] == nil ) then
        self:ShowCreate()
        return
    end

    self:ShowSelect()
end

--- Streams and plays the main-menu music file, invoking the callback once the channel is valid.
---@realm client
---@param callback? fun(channel: IGModAudioChannel) Called with the audio channel after playback starts.
function PANEL:PlayMusic(callback)
    sound.PlayFile("sound/" .. MARAUTH_CONFIG_MUSIC_MAIN, "noplay", function(channel, errorID, errorName)
        if ( !IsValid(channel) ) then return end

        if ( !IsValid(self) ) then
            channel:Stop()
            return
        end

        channel:SetVolume(0.75)
        channel:Play()

        self.music = channel

        if ( isfunction(callback) ) then
            callback(channel)
        end
    end)
end

--- Replaces the open page with a new one of `class`. The old page fades and slides out while the new one comes in from the side it sits on, so stepping forward and stepping back read as moving in opposite directions.
---@realm client
---@param class string The page's panel class.
---@return Panel page The new page.
function PANEL:ShowPage(class)
    local previous = self.page
    local fromRank = IsValid(previous) and PAGE_RANK[previous:GetName()] or 0
    local toRank = PAGE_RANK[class] or 0
    local direction = toRank >= fromRank and 1 or -1

    if ( IsValid(previous) ) then
        previous.menuDirection = direction
        previous:SetMouseInputEnabled(false)
        previous:SetKeyboardInputEnabled(false)
        previous:KillFocus()

        self.leaving[#self.leaving + 1] = previous
    end

    self.splash = nil
    self.select = nil
    self.create = nil

    local page = vgui.Create(class, self)
    page:SetName(class)
    page:SetSize(self:GetWide(), self:GetTall())
    page:SetAlpha(0)
    page.menuFrac = 0
    page.menuDirection = direction

    self.page = page
    self[PAGE_FIELD[class] or "page"] = page

    self:LayoutPage(page, 0)

    return page
end

--- Removes every page outright, the open one and any still fading out.
---@realm client
function PANEL:ClearPages()
    for i = 1, #self.leaving do
        if ( IsValid(self.leaving[i]) ) then
            self.leaving[i]:Remove()
        end
    end

    self.leaving = {}

    if ( IsValid(self.page) ) then
        self.page:Remove()
    end

    self.page = nil
    self.splash = nil
    self.select = nil
    self.create = nil
end

--- Opens the landing screen. Doubles as the "back to the start" step the selection screen and the creator use.
---@realm client
function PANEL:ShowSplash()
    self:ShowPage("marauth.main.splash")
end

--- Kept for callers written against the old splash, which faded on its own; the landing screen now leaves like any other page.
---@realm client
function PANEL:HideSplash()
end

--- Opens the character selection screen.
---@realm client
function PANEL:ShowSelect()
    self:ShowPage("marauth.main.select")
end

--- Opens the character creator.
---@realm client
function PANEL:ShowCreate()
    self:ShowPage("marauth.main.create")
end

--- Dismisses the menu outright, returning the player to the game underneath. Used when the menu is opened mid-session (the player already has a character): there is nothing to fade to, so the plain teardown applies and `OnRemove` stops the music.
---@realm client
function PANEL:Close()
    self:ClearPages()
    self:Remove()
end

--- Cross-fades the menu away: fades to black while the music fades out, removes the menu underneath, then lifts the black to reveal the game. Pass `bHoldBlack` to stop once the black is fully opaque and leave it up instead, which is what the spawn picker needs: it takes the camera behind the black and builds its rows there, then lifts it itself, so nothing between the menu tearing down and the picker painting is ever visible. The black is `marauth.fade`, painted over all VGUI rather than being a panel, so the menu's own removal cannot take it with it.
---@realm client
---@param callback? fun() Called once the black has fully lifted and the game is visible, or, when holding, as soon as the black is fully opaque.
---@param bHoldBlack? boolean Stop after the fade to black instead of lifting it, handing ownership of the black to the caller.
function PANEL:FadeOut(callback, bHoldBlack)
    if ( self.bFadingOut ) then return end

    self.bFadingOut = true

    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    self:FadeOutMusic(FADE_OUT_TIME)

    marauth.fade:To(255, FADE_OUT_TIME, 0, function()
        if ( IsValid(self) ) then
            self:Remove()
        end

        if ( bHoldBlack ) then
            if ( isfunction(callback) ) then
                callback()
            end

            return
        end

        marauth.fade:To(0, FADE_IN_TIME, FADE_HOLD_TIME, callback)
    end)
end

--- Ramps the menu music volume down to silence over the given duration; the ramp itself is driven by `Think`.
---@realm client
---@param duration number Seconds the music takes to reach silence.
function PANEL:FadeOutMusic(duration)
    if ( !IsValid(self.music) ) then return end

    self.musicFadeStart = RealTime()
    self.musicFadeDuration = math.max(duration, 0.01)
    self.musicFadeVolume = self.music:GetVolume()
end

--- Holds the menu while a request is with the server: the open page dims and stops taking input, and after a short grace a spinner and a line naming the wait show in the middle of the screen. Cleared by the reply, or after `BUSY_TIMEOUT` seconds with a notice when no reply comes.
---@realm client
---@param label? string What the menu is waiting on, such as "Loading character".
function PANEL:SetBusy(label)
    self.busyLabel = kit.Spaced(label or marauth.language:Get("character.busy.loading"))
    self.busyStart = RealTime()

    if ( !IsValid(self.page) ) then return end

    self.page:SetMouseInputEnabled(false)
    self.page:SetKeyboardInputEnabled(false)
    self.page:KillFocus()
end

--- Releases the menu after a request has been answered, giving the open page its input back.
---@realm client
function PANEL:ClearBusy()
    if ( !self.busyStart ) then return end

    self.busyStart = nil

    if ( !IsValid(self.page) ) then return end

    self.page:SetMouseInputEnabled(true)
    self.page:SetKeyboardInputEnabled(true)
end

--- True while the menu waits on the server.
---@realm client
---@return boolean
function PANEL:IsBusy()
    return self.busyStart != nil
end

--- Drives the loading line's fade and gives up on a request the server never answered.
---@realm client
function PANEL:ThinkBusy()
    local elapsed = self.busyStart and RealTime() - self.busyStart or 0

    self.busyFrac = kit.Damp(self.busyFrac, ( self.busyStart and elapsed > BUSY_GRACE ) and 1 or 0, MARAUTH_KIT_DAMP_SMOOTH)

    if ( !self.busyStart or elapsed < BUSY_TIMEOUT ) then return end

    self:ClearBusy()
    marauth.client:Notify(marauth.language:Get("character.busy.timeout"), MARAUTH_TYPE_NOTICE)
end

--- Hands a key press to the open page.
---@realm client
---@param key number The key code pressed.
function PANEL:OnKeyCodePressed(key)
    local page = self.page
    if ( self:IsBusy() or !IsValid(page) or !isfunction(page.OnMenuKey) ) then return end

    page:OnMenuKey(key)
end

--- Steps back when Escape is pressed on any page but the landing screen. The engine gives Escape to the pause menu rather than to `OnKeyCodePressed`, so this runs when the pause menu has just opened over the menu: it is closed again and the open delete dialog, or else the page, takes the step back.
---@realm client
function PANEL:TakeEscape()
    local page = self.page
    if ( !IsValid(page) or self.bFadingOut ) then return end

    if ( self:IsBusy() ) then
        kit.TakeEscape()
        return
    end

    if ( page == self.splash or !kit.TakeEscape() ) then return end

    local dialog = marauth.character.deleteDialog
    if ( IsValid(dialog) ) then
        dialog:Close()
        return
    end

    if ( isfunction(page.OnMenuEscape) ) then
        page:OnMenuEscape()
    end
end

--- Places a page by its transition fraction: sliding in from the side it sits on, and out toward the other.
---@realm client
---@param page Panel The page.
---@param frac number Transition fraction in [0, 1].
function PANEL:LayoutPage(page, frac)
    local eased = kit.Ease(frac)
    local offset = ( 1 - eased ) * ScreenScale(PAGE_SLIDE) * ( page.menuDirection or 1 )

    if ( page != self.page ) then
        offset = -offset
    end

    local dim = page == self.page and 1 - BUSY_DIM * kit.Ease(self.busyFrac or 0) or 1

    page:SetPos(math.floor(offset), 0)
    page:SetAlpha(255 * eased * dim)
end

--- Drives the page transitions, the Escape handling and the music fade.
---@realm client
function PANEL:Think()
    self:TakeEscape()
    self:ThinkBusy()

    local page = self.page
    if ( IsValid(page) and ( page.menuFrac < 1 or self.busyFrac > 0.001 ) ) then
        page.menuFrac = kit.Damp(page.menuFrac, 1, MARAUTH_KIT_DAMP_SMOOTH)
        self:LayoutPage(page, page.menuFrac)
    end

    for i = #self.leaving, 1, -1 do
        local leaving = self.leaving[i]

        if ( !IsValid(leaving) ) then
            table.remove(self.leaving, i)
            continue
        end

        leaving.menuFrac = kit.Damp(leaving.menuFrac or 1, 0, MARAUTH_KIT_DAMP_FAST)
        self:LayoutPage(leaving, leaving.menuFrac)

        if ( leaving.menuFrac <= 0.02 ) then
            leaving:Remove()
            table.remove(self.leaving, i)
        end
    end

    self:ThinkMusic()
end

--- Drives the music fade started by `FadeOutMusic`, stopping the channel once it reaches silence.
---@realm client
function PANEL:ThinkMusic()
    if ( !self.musicFadeStart ) then return end

    if ( !IsValid(self.music) ) then
        self.musicFadeStart = nil
        return
    end

    local fraction = math.Clamp(( RealTime() - self.musicFadeStart ) / self.musicFadeDuration, 0, 1)
    self.music:SetVolume(self.musicFadeVolume * ( 1 - fraction ))

    if ( fraction >= 1 ) then
        self.music:Stop()
        self.musicFadeStart = nil
    end
end

--- Sizes every page to the menu.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    for _, child in ipairs(self:GetChildren()) do
        child:SetSize(width, height)
    end
end

--- Stops the menu music when the panel is removed.
---@realm client
function PANEL:OnRemove()
    if ( IsValid(self.music) ) then
        self.music:Stop()
    end

    if ( marauth.ui.main == self ) then
        marauth.ui.main = nil
    end
end

--- Draws the menu over the live scene: a soft blur and a light wash so the scene camera still reads as the place, a vignette, and scrims along the top and bottom edges for the type that sits there.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    marauth.render.DrawBlur(0, 0, width, height)
    marauth.render().Rect(-1, -1, width + 2, height + 2):Color(0, 0, 0, 50):Draw()
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_VIGNETTE)
    marauth.render.DrawMaterial(0, 0, 0, width, height * 0.22, MARAUTH_COLOR_BLACK_60, MARAUTH_MATERIAL_GRADIENT_UP)
    marauth.render.DrawMaterial(0, 0, height * 0.7, width, height * 0.3, MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_GRADIENT_DOWN)
end

--- Draws the loading line over the dimmed page while the menu waits on the server: a turning arc on a faint ring, with what it is waiting on letterspaced under it.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PaintOver(width, height)
    local frac = kit.Ease(self.busyFrac or 0)
    if ( frac <= 0.01 ) then return end

    local cx, cy = width / 2, height / 2
    local radius = ScreenScale(6)
    local spin = RealTime() * 300

    marauth.render.DrawMaterial(0, cx - ScreenScale(80), cy - ScreenScale(40), ScreenScale(160), ScreenScale(80), ColorAlpha(MARAUTH_COLOR_BLACK, 140 * frac), MARAUTH_MATERIAL_GRADIENT_RADIAL)

    kit.Ring(cx, cy, radius, 2, ColorAlpha(MARAUTH_COLOR_WHITE, 25 * frac))
    kit.Arc(cx, cy, radius, 2, spin, 70 + 40 * math.sin(RealTime() * 2.4), ColorAlpha(MARAUTH_COLOR_WHITE, 230 * frac))

    draw.SimpleText(self.busyLabel or "", "marauth.kit.meta", cx, cy + radius + ScreenScale(7), ColorAlpha(MARAUTH_COLOR_WHITE, 170 * frac), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.main", PANEL, "EditablePanel")

--- Holds the main menu while a request is with the server. No-op when the menu is not open.
---@realm client
---@param label? string What the menu is waiting on, such as "Loading character".
function marauth.character:SetMenuBusy(label)
    local root = marauth.ui.main
    if ( !IsValid(root) ) then return end

    root:SetBusy(label)
end

--- Releases the main menu once the server has answered. No-op when the menu is not open or not waiting.
---@realm client
function marauth.character:ClearMenuBusy()
    local root = marauth.ui.main
    if ( !IsValid(root) ) then return end

    root:ClearBusy()
end

--- Releases the main menu when the server answers a character request.
---@realm client
local function clearMenuBusy()
    marauth.character:ClearMenuBusy()
end

hook.Add("OnCharacterRequestRefused", "marauth.main.busy", clearMenuBusy)
hook.Add("OnCharacterCreated", "marauth.main.busy", clearMenuBusy)
hook.Add("OnCharacterDeleted", "marauth.main.busy", clearMenuBusy)

-- A loaded character usually fades the menu away under its loading line; it is released only when nothing took the menu down, such as a spawn picker opening over it.
hook.Add("OnCharacterLoaded", "marauth.main.busy", function(client)
    if ( client != marauth.client ) then return end

    timer.Simple(0, function()
        local root = marauth.ui.main
        if ( !IsValid(root) or root.bFadingOut ) then return end

        root:ClearBusy()
    end)
end)

if ( IsValid(marauth.ui.main) ) then
    marauth.ui.main:Remove()

    timer.Simple(0, function()
        vgui.Create("marauth.main")
    end)
end

concommand.Add("marauth_ui_main", function()
    if ( IsValid(marauth.ui.main) ) then
        marauth.ui.main:Remove()
    else
        vgui.Create("marauth.main")
    end
end)
