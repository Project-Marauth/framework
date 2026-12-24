--- Spawn selection overlay and the fade state machine that hands the screen over to it. Painted with the framework's shared cinematic-mono family (`marauth.select.*` fonts plus `marauth.typography`), the same treatment the character selection screen and the credits tab use.
---@realm client

DEFINE_BASECLASS("marauth.button.base")

-- How long the client will hold a black screen waiting for `spawn.open` before deciding the picker is not coming and revealing normally. Fail-open on purpose: a prediction that disagrees with the server costs a delayed reveal, never a permanent black screen.
local HANDOFF_TIMEOUT = 4
-- Duration of the black being raised on the standalone (respawn) path, where no menu fade precedes it.
local BLACK_RAISE_TIME = 1
-- Duration of the cross-dissolve from black into the picker. Matches the boot curtain's reveal so the two read as one treatment.
local REVEAL_TIME = 1.2
-- Duration of the black raised the moment a zone is clicked, and how long the client waits for `spawn.close` before lifting it anyway.
local COMMIT_FADE_TIME = 0.4
local COMMIT_TIMEOUT = 4
-- Duration of the black lifting once the teleport is confirmed, and the beat held fully black before it starts.
local COMMIT_LIFT_TIME = 2
local COMMIT_HOLD_TIME = 0.4

--[[
    Zone row
]]

--- One selectable zone in the left column: label over its position count, with a ghost numeral behind them and a hairline that sweeps the bottom edge on hover. Modelled on `marauth.select.slot`, but the accent tracks hover rather than selection because a click commits outright and there is no persistent selection to show.
---@class marauth.spawn.zone : marauth.button.base
local ZONE = {}

AccessorFunc(ZONE, "pScreen", "Screen")

function ZONE:Init()
    BaseClass.Init(self)

    self:SetText("")
    self:SetCursor("hand")
end

--- Binds the row to a zone, caching the ghost numeral and its measured width so `Paint` never measures per frame.
---@realm client
---@param index number 1-based row index, rendered as the ghost numeral.
---@param label string Zone label, sent verbatim back to the server on click.
---@param count number How many spawn points the zone holds.
---@param subtext? string Replaces the position count under the label.
function ZONE:SetZone(index, label, count, subtext)
    self.zoneIndex = index
    self.label = label
    self.spacedLabel = marauth.typography.LetterSpace(marauth.language:Translate(label))
    self.numberText = string.format("%02d", index)
    self.countText = marauth.typography.LetterSpace(subtext or marauth.language:GetPlural("spawn.zone.count", count))

    surface.SetFont("marauth.select.ghost")
    self.ghostWidth = surface.GetTextSize(self.numberText)
end

--- Swings the camera to this zone as the cursor arrives, so the column doubles as a tour of the postings rather than a list of names the player has to take on trust.
---@realm client
function ZONE:OnCursorEntered()
    BaseClass.OnCursorEntered(self)

    local screen = self:GetScreen()
    if ( !IsValid(screen) ) then return end

    screen:PreviewZone(self.zoneIndex)
end

--- Commits this zone through the owning screen.
---@realm client
function ZONE:DoClick()
    local screen = self:GetScreen()
    if ( !IsValid(screen) or !isstring(self.label) ) then return end

    screen:OnSelect(self.label)
end

function ZONE:Paint(width, height)
    local a = marauth.typography.GetRevealFrac(self)
    if ( a <= 0 ) then return end

    local frac = self:UpdateHoverFrac()
    local xOffset = ( 1 - a ) * ScreenScale(4)

    marauth.render.Draw(0, xOffset, 0, width, height, ColorAlpha(MARAUTH_COLOR_BLACK, Lerp(frac, 120, 178) * a))
    marauth.render.DrawMaterial(0, xOffset, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 8, 20) * a), MARAUTH_MATERIAL_GRADIENT_RIGHT)
    marauth.render.DrawOutlined(0, xOffset, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 20, 51) * a))

    draw.SimpleText(self.numberText or "", "marauth.select.ghost", width - ScreenScale(2) + xOffset, height / 2, ColorAlpha(MARAUTH_COLOR_WHITE, 10 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    local textX = ScreenScale(4) + xOffset
    draw.SimpleText(self.spacedLabel or "", "marauth.select.name", textX, height * 0.36, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(self.countText or "", "marauth.select.subtext", textX, height * 0.68, ColorAlpha(MARAUTH_COLOR_WHITE, 102 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    marauth.render.Draw(0, xOffset, height - 1, width * frac * a, 1, MARAUTH_COLOR_WHITE_70)
end

function ZONE:PaintOver(width, height)
end

vgui.Register("marauth.spawn.zone", ZONE, "marauth.button.base")

--[[
    Screen
]]

--- Full-screen spawn selection overlay: a left column of zone rows over a framed shot of the player's own character. Stands alone rather than living inside `marauth.main`, because it has to work identically on a respawn where no menu exists.
---@class marauth.spawn.screen : EditablePanel
local PANEL = {}

function PANEL:Init()
    if ( IsValid(marauth.ui.spawn) ) then
        marauth.ui.spawn:Remove()
    end

    marauth.ui.spawn = self

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:MakePopup()

    self.spacedTitle = marauth.typography.LetterSpace(marauth.language:Get("spawn.title"))

    self.column = vgui.Create("Panel", self)
    self.column:Dock(LEFT)
    self.column:SetWide(ScrW() * 0.24)
    self.column:DockMargin(ScreenScale(24), ScreenScale(30), ScreenScale(16), ScreenScale(16))

    self.list = vgui.Create("DScrollPanel", self.column)
    self.list:Dock(FILL)
    self.list:GetVBar():SetWide(0)
end

--- Builds the rows from a `spawn.open` payload and arms the selection camera. The camera is armed here rather than after the reveal so the black lifts onto the framed shot instead of a frame of first person.
---@realm client
---@param payload table The `spawn.open` payload.
function PANEL:SetPayload(payload)
    self.payload = payload
    self.previewIndex = nil

    marauth.spawn:ArmCamera()

    self.list:Clear()

    self.rows = {}

    local zones = istable(payload) and payload.zones or {}
    for i = 1, #zones do
        local row = self.list:Add("marauth.spawn.zone")
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, ScreenScale(2))
        row:SetTall(ScreenScale(22))
        row:SetScreen(self)
        row:SetZone(i, zones[i].label, tonumber(zones[i].count) or 0, zones[i].subtext)
        marauth.typography.SetRevealIndex(row, i - 1)

        self.rows[i] = row
    end

    self:PreviewZone(1)
end

--- Swings the camera to a zone and marks its row as the one being looked at. No-op for a zone the server sent without a position, which only happens if a schema mutates its spawn table between the payload being built and the player looking at it.
---@realm client
---@param index number 1-based row index.
function PANEL:PreviewZone(index)
    if ( self.bCommitting or self.previewIndex == index ) then return end

    local zones = istable(self.payload) and self.payload.zones or nil
    local zone = zones and zones[index] or nil
    if ( !istable(zone) or !isvector(zone.position) ) then return end

    self.previewIndex = index

    for i = 1, #self.rows do
        self.rows[i]:SetSelected(i == index)
    end

    marauth.spawn:SetPreview(zone.position, zone.label)
end

--- Sends the pick and hands the screen back to the fade machine. Guarded so a double click cannot send two selections, which the server would refuse on sequence anyway but which would still cost the player a refusal notification.
---@realm client
---@param label string The chosen zone label.
function PANEL:OnSelect(label)
    if ( self.bCommitting or !istable(self.payload) ) then return end

    self.bCommitting = true
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    net.Start("marauth.spawn.select")
        net.WriteUInt(self.payload.sequence, 32)
        net.WriteString(label)
    net.SendToServer()

    marauth.spawn:BeginCommit()
end

--- Re-enables input after a refused pick so the player can choose again.
---@realm client
function PANEL:AllowInput()
    self.bCommitting = false
    self:SetMouseInputEnabled(true)
    self:SetKeyboardInputEnabled(true)
end

function PANEL:OnScreenSizeChanged()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)

    if ( IsValid(self.column) ) then
        self.column:SetWide(ScrW() * 0.24)
    end
end

--- Releases the camera when the overlay goes away, however it went away.
---@realm client
function PANEL:OnRemove()
    marauth.spawn:ReleaseCamera()
end

function PANEL:Paint(width, height)
    local x = ScreenScale(24)
    local y = ScreenScale(16)

    draw.SimpleText(self.spacedTitle, "marauth.select.title", x, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    surface.SetFont("marauth.select.title")
    local titleWidth, titleTall = surface.GetTextSize(self.spacedTitle)

    local ruleX = x + titleWidth + ScreenScale(6)
    marauth.render.Draw(0, ruleX, y + titleTall / 2, width - ruleX - ScreenScale(24), 1, MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.spawn.screen", PANEL, "EditablePanel")

--[[
    Fade handoff state machine
]]

--- True when the black is up and holding rather than on its way out. A lifting black reads as no cover at all, because anything built behind one would be revealed mid-fade.
---@realm client
---@return boolean bCovered
function marauth.spawn:HasBlack()
    return marauth.fade:IsCovering()
end

--- Raises the shared black layer to fully opaque. `marauth.fade` is painted over all VGUI rather than being a panel, so it survives the menu underneath it being torn down mid-sequence, needs no fronting against the picker's `MakePopup`, and cannot swallow the clicks it is there to hide.
---@realm client
---@param duration number Seconds the raise takes.
---@param callback? fun() Called once the black is fully opaque.
function marauth.spawn:RaiseBlack(duration, callback)
    self.bRaising = true

    marauth.fade:To(255, duration, 0, function()
        marauth.spawn.bRaising = false

        if ( isfunction(callback) ) then
            callback()
        end
    end)
end

--- Lifts the black. Safe to call when there is none up, and safe to interrupt with `RaiseBlack`.
---@realm client
---@param duration? number Seconds the lift takes; defaults to the reveal duration.
---@param delay? number Seconds held fully black before the lift starts.
function marauth.spawn:LowerBlack(duration, delay)
    self.bRaising = false

    if ( marauth.fade:GetAlpha() <= 0 and !marauth.fade:IsTweening() ) then return end

    marauth.fade:To(0, duration or REVEAL_TIME, delay or 0)
end

--- Takes ownership of the post-load reveal when this character is going to be offered a picker, raising the black and arming the fail-open watchdog. Returns true so the caller stands down. The prediction is possible at all because `sh_spawn.lua` is shared: faction tables exist clientside and load options arrive as a count on the character, so `ShouldOfferPicker` answers identically on both realms, which matters because `character.loaded` is always sent before the server has even decided to send `spawn.open`.
---@realm client
---@param character table|nil The character that just loaded.
---@return boolean bClaimed True when the spawn service now owns the reveal.
function marauth.spawn:BeginHandoff(character)
    if ( !self:ShouldOfferPicker(character, nil, self:GetLoadOptionCount(character)) ) then return false end
    if ( self.bAwaitingOpen or self:IsOpen() ) then return true end

    self.bAwaitingOpen = true

    timer.Create("marauth.spawn.handoff", HANDOFF_TIMEOUT, 1, function()
        marauth.spawn:AbortHandoff()
    end)

    if ( IsValid(marauth.ui.main) ) then
        self.bRaising = true

        marauth.ui.main:FadeOut(function()
            marauth.spawn.bRaising = false
            marauth.spawn:OnBlackReady()
        end, true)

        return true
    end

    self:RaiseBlack(BLACK_RAISE_TIME, function()
        marauth.spawn:OnBlackReady()
    end)

    return true
end

--- Called once the screen is fully black. Together with the `spawn.open` receiver this collapses the two possible orderings (payload during the fade, or after it) into one path: whichever arrives second builds the picker.
---@realm client
function marauth.spawn:OnBlackReady()
    if ( !istable(self.payload) and !self.bAwaitingOpen ) then
        self:AbortHandoff()
        return
    end

    self:TryBuild()
end

--- Stores an incoming payload and builds as soon as the black is ready. On the respawn path nothing raised a black for us, so raise one here.
---@realm client
---@param payload table The `spawn.open` payload.
function marauth.spawn:Receive(payload)
    self.payload = payload
    self.bAwaitingOpen = false

    if ( IsValid(marauth.ui.spawn) and !self:HasBlack() and !self.bRaising ) then
        marauth.ui.spawn:SetPayload(payload)
        marauth.ui.spawn:AllowInput()

        return
    end

    if ( !self:HasBlack() and !self.bRaising ) then
        self:RaiseBlack(BLACK_RAISE_TIME, function()
            marauth.spawn:OnBlackReady()
        end)

        return
    end

    self:TryBuild()
end

--- Builds the picker behind the black and cross-dissolves the two, but only once both the black and the payload are present.
---@realm client
function marauth.spawn:TryBuild()
    if ( !istable(self.payload) ) then return end
    if ( !self:HasBlack() or self.bRaising ) then return end

    timer.Remove("marauth.spawn.handoff")

    local screen = vgui.Create("marauth.spawn.screen")
    screen:SetPayload(self.payload)
    screen:SetAlpha(0)
    screen:AlphaTo(255, REVEAL_TIME, 0)

    self:LowerBlack(REVEAL_TIME, 0)
end

--- Gives up on a picker that never arrived and reveals the world normally. Reached when the client predicted an offer the server declined (a `PlayerShouldSelectSpawn` veto, a role change between the two decisions) or when a message was lost.
---@realm client
function marauth.spawn:AbortHandoff()
    timer.Remove("marauth.spawn.handoff")

    self.bAwaitingOpen = false
    self.payload = nil

    if ( self.bRaising ) then return end

    self:LowerBlack(REVEAL_TIME, 0)
end

--- Raises the black over the picker the instant a zone is clicked, and arms the watchdog that lifts it even if `spawn.close` never lands.
---@realm client
function marauth.spawn:BeginCommit()
    self.bFinishQueued = false

    self:RaiseBlack(COMMIT_FADE_TIME, function()
        if ( IsValid(marauth.ui.spawn) ) then
            marauth.ui.spawn:Remove()
        end

        if ( !marauth.spawn.bFinishQueued ) then return end

        marauth.spawn.bFinishQueued = false
        marauth.spawn:FinishCommit()
    end)

    timer.Create("marauth.spawn.commit", COMMIT_TIMEOUT, 1, function()
        marauth.spawn:FinishCommit()
    end)
end

--- Lifts the black onto the new position once the server confirms the teleport landed. Queued rather than run immediately when the commit black is still rising, so the two tweens never fight over the same panel.
---@realm client
function marauth.spawn:FinishCommit()
    if ( self.bRaising ) then
        self.bFinishQueued = true
        return
    end

    if ( IsValid(marauth.ui.spawn) and !self:HasBlack() ) then
        self:BeginCommit()
        self.bFinishQueued = true

        return
    end

    timer.Remove("marauth.spawn.commit")

    self.payload = nil

    if ( IsValid(marauth.ui.spawn) ) then
        marauth.ui.spawn:Remove()
    end

    self:LowerBlack(COMMIT_LIFT_TIME, COMMIT_HOLD_TIME)
end

--- Surfaces a refused pick and puts the player back in front of the menu. When the overlay is already gone the server's re-send rebuilds it behind the black that is still up, so the handoff watchdog is re-armed to cover a re-send that never comes.
---@realm client
---@param reason string Human-readable refusal from the server.
function marauth.spawn:OnRefused(reason)
    timer.Remove("marauth.spawn.commit")

    self.bFinishQueued = false

    marauth.client:Notify(reason, MARAUTH_TYPE_ALERT)

    local screen = marauth.ui.spawn
    if ( IsValid(screen) ) then
        screen:AllowInput()
        self:LowerBlack(COMMIT_FADE_TIME, 0)
        return
    end

    self.bAwaitingOpen = true

    timer.Create("marauth.spawn.handoff", HANDOFF_TIMEOUT, 1, function()
        marauth.spawn:AbortHandoff()
    end)
end

--- Opens the picker against the local player's own zones without a server round trip, for iterating on the screen and camera.
---@realm client
function marauth.spawn:ShowLocalPreview()
    local character = marauth.client:GetCharacter()
    local labels = self:GetZoneLabels(character)

    if ( labels[1] == nil ) then
        marauth.client:Notify(marauth.language:Get("spawn.noZones.faction", game.GetMap()), MARAUTH_TYPE_NOTICE)
        return
    end

    local zones = {}
    for i = 1, #labels do
        zones[i] = {
            label = labels[i],
            count = self:GetZonePointCount(character, labels[i]),
            position = self:PickPointInZone(character, labels[i])
        }
    end

    local screen = vgui.Create("marauth.spawn.screen")
    screen:SetPayload({ sequence = 0, reason = MARAUTH_SPAWN_REASON_MANUAL, zones = zones })
end

-- Rebuilding on autorefresh would leave a screen with no session behind it, so the live one is simply dropped.
if ( IsValid(marauth.ui.spawn) ) then
    marauth.ui.spawn:Remove()

    timer.Simple(0.1, function()
        marauth.spawn:ShowLocalPreview()
    end)
end

concommand.Add("marauth_ui_spawns", function()
    if ( IsValid(marauth.ui.spawn) ) then
        marauth.ui.spawn:Remove()
        return
    end

    marauth.spawn:ShowLocalPreview()
end)
