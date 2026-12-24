--- Character selection screen (`marauth.main.select`), kept minimal so the character carries it: the selected character fills the screen from the knees up, turned by dragging, with only their name, a short line about them and PLAY under them. A row of short marks along the foot shows the slots, chevrons at the screen edges step between characters, and RETURN and DELETE are plain text in the top corners. Changing character slides the figure out of frame and the next one in from the other side, never fading it. Empty marks open the creator, Enter plays, and deletion sits behind a type-the-name confirmation.
---@realm client

marauth.character = marauth.character or {}

local kit = marauth.kit

-- Camera for the figure: straight on from the knees up, close enough that the character fills the height of the screen.
local STAGE_CAMERA = {
    pos = Vector(200, 0, 44),
    look = Vector(0, 0, 44),
    fov = 30,
}

-- World units a figure travels sideways to leave or enter the frame, and the seconds each half of the swap takes.
local SLIDE_DISTANCE = 90
local SLIDE_OUT_TIME = 0.22
local SLIDE_IN_TIME = 0.55

-- `ScreenScale` units the name travels with the figure, so it reads as part of the same move.
local INFO_SLIDE = 8

-- Where the name, the line under it, PLAY and the slot marks sit, in `ScreenScale` units up from the foot of the screen.
local NAME_RISE = 70
local LINE_RISE = 58
local PLAY_RISE = 48
local MARKS_RISE = 18

-- The opening, in seconds from the screen appearing: when each piece starts to settle in and how long it takes. The figure and its name arrive on their own slide; the rest follows around them.
local INTRO_LINKS_AT = 0.15
local INTRO_PLAY_AT = 0.35
local INTRO_ARROWS_AT = 0.45
local INTRO_MARKS_AT = 0.5
local INTRO_MARK_STAGGER = 0.06
local INTRO_LENGTH = 0.55

-- Seconds the screen takes to clear before the creator is asked for: the figure slides out of frame and everything else lifts or sinks away.
local LEAVE_TIME = 0.4

--- How far a piece of the opening has settled, eased, in [0, 1].
---@realm client
---@param start number When the screen opened, from `RealTime`.
---@param at number Seconds after opening the piece starts.
---@return number frac
local function intro(start, at)
    return kit.Ease(math.Clamp(( RealTime() - start - at ) / INTRO_LENGTH, 0, 1))
end

--- Dresses a preview model panel to match a stored character. Routed through the creator's own dressing path so the face the selection screen shows is assembled exactly the way the creator assembled it.
---@realm client
---@param modelPanel Panel Preview panel whose `Entity` is dressed.
---@param character table|nil Stored character payload.
local function applyCharacter(modelPanel, character)
    marauth.create:Dress(modelPanel, marauth.create:LookFromCharacter(character))
end

--- Formats a unix timestamp as a short date for the dossier. Characters created before the timestamp columns were populated read as Unknown rather than an epoch date.
---@realm client
---@param timestamp number|nil Unix timestamp.
---@return string
local function formatDate(timestamp)
    timestamp = tonumber(timestamp)
    if ( !timestamp or timestamp <= 0 ) then return marauth.language:Get("character.common.unknown") end

    return os.date("%d %b %Y", timestamp)
end

--- Describes when a character was last played, relative while recent and as a date once it is older than a week.
---@realm client
---@param timestamp number|nil Unix timestamp.
---@return string
local function formatLastSeen(timestamp)
    timestamp = tonumber(timestamp)
    if ( !timestamp or timestamp <= 0 ) then return marauth.language:Get("character.common.never") end
    if ( os.time() - timestamp > 604800 ) then return formatDate(timestamp) end

    return kit.RelativeTime(timestamp)
end

--- The display name of a character's faction.
---@realm client
---@param character table Stored character payload.
---@return string
local function factionName(character)
    local faction = character:GetFactionTable()

    return istable(faction) and marauth.language:Translate(faction.name or faction.Name) or marauth.language:Get("character.common.unaffiliated")
end

--- True when the local player's character list has been networked, as opposed to being empty because it has not arrived yet.
---@realm client
---@return boolean
function marauth.character:HasCharacterList()
    local client = marauth.client
    if ( !IsValid(client) ) then return false end

    local stored = client:GetTable().marauth

    return istable(stored) and istable(stored.characters)
end

--- The local player's character that was played most recently, or nil when they own none. The landing screen offers it as Continue.
---@realm client
---@return table|nil character
function marauth.character:GetLastPlayed()
    local characters = marauth.client:GetCharacters()
    local best, bestTime = nil, -1

    for i = 1, #characters do
        local time = tonumber(characters[i].lastUse) or 0
        if ( time > bestTime ) then
            best, bestTime = characters[i], time
        end
    end

    return best
end

--- Asks the server to load one of the local player's characters. Playing the character already in use only closes the menu, and playing a different one while a character is active is refused with a notice, since the player must leave it first. The menu stays up until the server answers with `character.loaded`, which fades it away from `GM:OnCharacterLoaded`.
---@realm client
---@param character table Stored character payload.
---@return boolean bSent True when a load request was sent.
function marauth.character:RequestPlay(character)
    if ( !istable(character) ) then return false end

    local client = marauth.client
    local active = client:GetCharacter()

    if ( istable(active) ) then
        if ( active:GetID() != character:GetID() ) then
            client:EmitSound("buttons/button10.wav", 75, 100, 0.4)
            client:Notify(marauth.language:Get("character.load.leavefirst"), MARAUTH_TYPE_NOTICE)
            return false
        end

        if ( IsValid(marauth.ui.main) ) then
            marauth.ui.main:Close()
        end

        return false
    end

    net.Start("marauth.character.load")
        net.WriteUInt(character:GetID(), 32)
    net.SendToServer()

    marauth.character:SetMenuBusy(marauth.language:Get("character.busy.loadingname", character:GetName()))

    return true
end

--[[
    Text link
]]

--- A plain letterspaced label that brightens on hover, with an optional glyph before it, for the actions that should stay out of the way.
---@class marauth.select.link : marauth.button.base
local LINK = {}

function LINK:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(10))
    self.accent = MARAUTH_COLOR_WHITE
end

--- Sets the label, the glyph drawn before it and the colour it turns on hover, then sizes the link to fit.
---@realm client
---@param text string Label, letterspaced here.
---@param glyph? string Glyph name drawn before the label.
---@param accent? Color Colour on hover; white when omitted.
function LINK:SetLink(text, glyph, accent)
    self.label = kit.Spaced(text)
    self.glyph = glyph
    self.accent = accent or MARAUTH_COLOR_WHITE

    local glyphWide = glyph and ScreenScale(7) or 0

    self:SetWide(kit.TextSize(self.label, "marauth.kit.meta") + glyphWide)
end

--- Sets what the link does when pressed.
---@realm client
---@param callback function
function LINK:SetCallback(callback)
    self.callback = callback
end

function LINK:DoClick()
    if ( !self.callback ) then return end

    self.callback()
end

function LINK:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local color = Color(Lerp(frac, 255, self.accent.r), Lerp(frac, 255, self.accent.g), Lerp(frac, 255, self.accent.b), Lerp(frac, 110, 255))
    local x = 0

    if ( self.glyph ) then
        marauth.glyph:DrawCentered(self.glyph, ScreenScale(2), height / 2, height * 0.6, color)
        x = ScreenScale(7)
    end

    draw.SimpleText(self.label or "", "marauth.kit.meta", x, height / 2, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function LINK:PaintOver()
end

vgui.Register("marauth.select.link", LINK, "marauth.button.base")

--[[
    Slot mark
]]

--- One short mark in the row along the foot of the screen, standing for a slot: bright and wide for the selected character, dim for the others and fainter still for an empty slot. Pressing a mark selects its character, or opens the creator from an empty one.
---@class marauth.select.slot : marauth.button.base
local SLOT = {}

AccessorFunc(SLOT, "pScreen", "Screen")

function SLOT:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
end

--- Binds the mark to a slot index and the character occupying it. Pass nil for `character` for an empty slot.
---@realm client
---@param index number 1-based slot index.
---@param character table|nil Stored character payload, or nil for an empty slot.
function SLOT:SetSlot(index, character)
    self.slotIndex = index
    self.character = character
    self.bActive = false

    if ( !istable(character) ) then return end

    local active = marauth.client:GetCharacter()

    self.bActive = istable(active) and active:GetID() == character:GetID()
end

function SLOT:DoClick()
    local screen = self:GetScreen()
    if ( !IsValid(screen) ) then return end

    if ( !istable(self.character) ) then
        screen:OpenCreator()
        return
    end

    screen:SelectSlot(self.slotIndex)
end

function SLOT:Paint(width, height)
    local screen = self:GetScreen()
    local arrive = IsValid(screen) and intro(screen.openTime or 0, INTRO_MARKS_AT + ( self.slotIndex - 1 ) * INTRO_MARK_STAGGER) * ( 1 - screen:GetLeave() ) or 1
    local frac = kit.Hover(self, self:IsHovered())
    local selected = kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
    local rest = istable(self.character) and 70 or 25
    local markWide = Lerp(kit.Ease(selected), width * 0.45, width) * arrive
    local alpha = math.max(Lerp(frac, rest, 180), 255 * selected) * arrive

    self.selectedFrac = selected

    marauth.render.Draw(0, ( width - markWide ) / 2, height / 2 - 1 + ( 1 - arrive ) * ScreenScale(3), markWide, 2, ColorAlpha(MARAUTH_COLOR_WHITE, alpha))
end

function SLOT:PaintOver()
end

vgui.Register("marauth.select.slot", SLOT, "marauth.button.base")

--[[
    Step arrow
]]

--- A bare chevron at the edge of the screen that steps to the previous or next character.
---@class marauth.select.arrow : marauth.button.base
local ARROW = {}

AccessorFunc(ARROW, "pScreen", "Screen")

function ARROW:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetDirection(1)
end

--- Points the arrow: -1 steps back, 1 steps forward.
---@realm client
---@param direction number -1 or 1.
function ARROW:SetDirection(direction)
    self.direction = direction < 0 and -1 or 1
    self.glyph = self.direction < 0 and "chevron-left" or "chevron-right"
end

function ARROW:DoClick()
    local screen = self:GetScreen()
    if ( !IsValid(screen) ) then return end

    screen:StepSelection(self.direction)
end

function ARROW:Paint(width, height)
    local frac = kit.Hover(self, self:IsHovered())
    local nudge = self.direction * ScreenScale(1) * frac

    marauth.glyph:DrawCentered(self.glyph, width / 2 + nudge, height / 2, height * 0.6, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 60, 255)))
end

function ARROW:PaintOver()
end

vgui.Register("marauth.select.arrow", ARROW, "marauth.button.base")

--[[
    Stage
]]

--- The character, filling the screen from the knees up over a pool of shade and turned by dragging, with their name and a short line about them painted over the foot of the figure. Changing character plays in two beats that never overlap: the old figure slides out of frame the way the selection moved, then the new one slides in from the other side and settles, the name travelling a short way with it. The figure is never faded. With nothing to show it carries the empty state instead: a line while the list is still arriving, or an invitation to create the first character.
---@class marauth.select.stage : Panel
local STAGE = {}

AccessorFunc(STAGE, "pScreen", "Screen")

function STAGE:Init()
    self.model = vgui.Create("marauth.model", self)
    self.model:SetFOV(STAGE_CAMERA.fov)
    self.model:SetCamPos(STAGE_CAMERA.pos)
    self.model:SetLookAt(STAGE_CAMERA.look)
    self.model:SetTurntable(true)
    self.model:SetVisible(false)

    self.create = vgui.Create("marauth.kit.action", self)
    self.create:SetAction(marauth.language:Get("character.empty.create"))
    self.create:SetGlyph("user-round")
    self.create:SetPrimary(true)
    self.create:SetTall(ScreenScale(12))
    self.create:SetVisible(false)
    self.create:SetCallback(function() self:OnCreate() end)

    self.direction = 1
    self.offset = 0
    self.presence = 0
    self.emptyTitle = kit.Spaced(marauth.language:Get("character.empty.title"))
    self.loadingTitle = kit.Spaced(marauth.language:Get("character.empty.loading"))
end

--- Queues a character for the stage. With a figure already standing, it slides out first and the swap happens in `Think`; otherwise the new one slides straight in. Pass nil to clear the stage.
---@realm client
---@param character table|nil Stored character payload.
---@param bActive? boolean True when this is the character currently being played.
---@param direction? number 1 when the selection moved forward, -1 when it moved back.
function STAGE:SetCharacter(character, bActive, direction)
    if ( character == self.shown and self.bShownActive == ( bActive == true ) and !self.bSwapping ) then return end

    self.pending = character
    self.bPendingActive = bActive == true
    self.direction = ( direction or 1 ) < 0 and -1 or 1

    if ( !istable(self.shown) ) then
        self:ApplyPending()
        return
    end

    if ( self.bSwapping ) then return end

    self.bSwapping = true
    self.swapStart = RealTime()
end

--- Shows the empty state's invitation to create a character, or hides it.
---@realm client
---@param bShow boolean
function STAGE:SetCreateVisible(bShow)
    self.create:SetVisible(bShow == true)
    self:InvalidateLayout()
end

--- Forwards the empty state's action to the owning screen.
---@realm client
function STAGE:OnCreate()
    local screen = self:GetScreen()
    if ( !IsValid(screen) ) then return end

    screen:OpenCreator()
end

-- Seconds a listed character has been played. The list holds the copy restored at join, so the character in use is read from the live copy, whose session is still running.
local function playTimeOf(character, bActive)
    local active = bActive and marauth.client:GetCharacter()
    if ( istable(active) and active:GetID() == character:GetID() ) then return active:GetPlayTime() end

    return character:GetPlayTime()
end

--- Applies the queued character: dresses the figure, turns it back to face the camera, sets the name and line painted under it and starts the slide in.
---@realm client
function STAGE:ApplyPending()
    self.shown = self.pending
    self.bShownActive = self.bPendingActive
    self.bSwapping = false
    self.enterStart = RealTime()

    self.model:SetVisible(istable(self.shown))

    if ( !istable(self.shown) ) then return end

    applyCharacter(self.model, self.shown)
    self.model:ResetTurn(true)
    self.model:SetSlideOffset(self.direction * SLIDE_DISTANCE)

    self.name = self.shown:GetName()
    self.line = marauth.language:Get("character.stage.line", factionName(self.shown), self.bShownActive and marauth.language:Get("character.stage.playing") or marauth.language:Get("character.stage.lastplayed", formatLastSeen(self.shown.lastUse)), marauth.util:FormatDuration(playTimeOf(self.shown, self.bShownActive)))
end

--- Advances the swap: accelerates the old figure out of frame, then eases the new one in and lets it settle.
---@realm client
function STAGE:Think()
    if ( self.leaveStart ) then
        local out = math.Clamp(( RealTime() - self.leaveStart ) / LEAVE_TIME, 0, 1)
        local eased = out * out

        self.offset = -eased
        self.presence = istable(self.shown) and 1 - eased or 0
    elseif ( self.bSwapping ) then
        local out = math.Clamp(( RealTime() - self.swapStart ) / SLIDE_OUT_TIME, 0, 1)
        local eased = out * out

        self.offset = -self.direction * eased
        self.presence = 1 - eased

        if ( out >= 1 ) then
            self:ApplyPending()
            self.offset, self.presence = self.direction, 0
        end
    else
        local enter = math.Clamp(( RealTime() - ( self.enterStart or 0 ) ) / SLIDE_IN_TIME, 0, 1)
        local eased = 1 - ( 1 - enter ) ^ 3

        self.offset = self.direction * ( 1 - eased )
        self.presence = istable(self.shown) and eased or 0
    end

    self.model:SetSlideOffset(self.offset * SLIDE_DISTANCE)
end

--- Slides the figure out of frame to the left and fades its name, for the screen leaving toward the creator.
---@realm client
function STAGE:Leave()
    self.leaveStart = RealTime()
    self.create:SetVisible(false)
end

function STAGE:PerformLayout(width, height)
    self.model:SetPos(0, 0)
    self.model:SetSize(width, height)

    self.create:FitToLabel()
    self.create:SetPos(math.floor(( width - self.create:GetWide() ) / 2), math.floor(height * 0.5 + ScreenScale(6)))
end

--- Draws the pool of shade the figure stands in and, with no character shown, the empty state's text.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function STAGE:Paint(width, height)
    marauth.render.DrawMaterial(0, width * 0.25, -height * 0.1, width * 0.5, height * 1.2, ColorAlpha(MARAUTH_COLOR_BLACK, 120), MARAUTH_MATERIAL_GRADIENT_RADIAL)

    if ( istable(self.shown) or self.bSwapping ) then return end

    local screen = self:GetScreen()
    local title, body = self.emptyTitle, marauth.language:Get("character.empty.body")

    if ( IsValid(screen) and screen.bLoading ) then
        title, body = self.loadingTitle, marauth.language:Get("character.loading.body")
    end

    draw.SimpleText(title, "marauth.kit.section", width / 2, height * 0.5 - ScreenScale(10), MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(body, "marauth.kit.body", width / 2, height * 0.5 - ScreenScale(2), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Draws a band of shade over the foot of the figure and the name and line over it, travelling and settling with the figure.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function STAGE:PaintOver(width, height)
    local shadeTall = ScreenScale(120)

    marauth.render.DrawMaterial(0, 0, height - shadeTall, width, shadeTall, MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_GRADIENT_DOWN)

    if ( !isstring(self.name) or self.presence <= 0.01 ) then return end

    local x = width / 2 + self.offset * ScreenScale(INFO_SLIDE)

    draw.SimpleText(kit.Ellipsize(self.name, "marauth.kit.display", width * 0.6), "marauth.kit.display", x, height - ScreenScale(NAME_RISE), ColorAlpha(MARAUTH_COLOR_WHITE, 255 * self.presence), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(self.line or "", "marauth.kit.small", x, height - ScreenScale(LINE_RISE), ColorAlpha(MARAUTH_COLOR_WHITE_50, MARAUTH_COLOR_WHITE_50.a * self.presence), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.select.stage", STAGE, "Panel")

--[[
    Delete confirmation
]]

--- Opens the type-the-name deletion confirmation for a character. Deletion is irreversible and cascades to the character's inventory, so DELETE stays locked until the typed text matches the character's name (case-insensitively, whitespace trimmed). Enter in the field confirms. Only one dialog is open at a time.
---@realm client
---@param character table Stored character payload.
---@return Panel|nil modal The dialog, or nil for a character without a persisted id.
function marauth.character.OpenDeleteDialog(character)
    if ( !istable(character) or character:GetID() <= 0 ) then return nil end

    if ( IsValid(marauth.character.deleteDialog) ) then
        marauth.character.deleteDialog:Close()
    end

    local name = character:GetName()
    local characterID = character:GetID()
    local wide = math.min(ScreenScale(180), ScrW() * 0.9)
    local body = marauth.language:Get("character.delete.body", name)
    local lines = kit.WrapText(body, "marauth.kit.body", wide - ScreenScale(16))
    local _, lineTall = kit.TextSize("A", "marauth.kit.body")

    local modal = kit.Modal(marauth.language:Get("character.delete.title"), wide, ScreenScale(70) + math.max(1, #lines) * lineTall)
    marauth.character.deleteDialog = modal

    kit.Body(modal, body, MARAUTH_COLOR_WHITE_70)

    local entry = kit.Field(modal, marauth.language:Get("character.delete.field"), name)
    marauth.character:RestrictNameEntry(entry)

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(11))

    local cancel = kit.Action(row, marauth.language:Get("character.action.cancel"), function()
        modal:Close()
    end)

    cancel:Dock(LEFT)
    cancel:DockMargin(0, 0, ScreenScale(3), 0)

    local confirm = kit.Action(row, marauth.language:Get("character.action.delete"), nil, { accent = MARAUTH_COLOR_ERROR, bLocked = true })
    confirm:Dock(FILL)

    local function isArmed()
        return string.lower(string.Trim(entry:GetValue() or "")) == string.lower(name)
    end

    local function submit()
        if ( !isArmed() ) then
            marauth.client:EmitSound("buttons/button10.wav", 75, 100, 0.4)
            return
        end

        net.Start("marauth.character.delete")
            net.WriteUInt(characterID, 32)
        net.SendToServer()

        modal:Close()
        marauth.character:SetMenuBusy(marauth.language:Get("character.busy.deleting", name))
    end

    confirm:SetCallback(submit)
    entry.OnEnter = submit

    entry.OnChange = function()
        confirm:SetLocked(!isArmed())
    end

    row.PerformLayout = function(_, width)
        cancel:SetWide(math.floor(width * 0.35))
    end

    entry:RequestFocus()

    return modal
end


--[[
    Selection screen
]]

---@class marauth.main.select : EditablePanel
local PANEL = {}

function PANEL:Init()
    if ( IsValid(marauth.ui.select) ) then
        marauth.ui.select:Remove()
    end

    marauth.ui.select = self

    self.stage = vgui.Create("marauth.select.stage", self)
    self.stage:SetScreen(self)

    self.marks = vgui.Create("EditablePanel", self)

    self.previous = vgui.Create("marauth.select.arrow", self)
    self.previous:SetScreen(self)
    self.previous:SetDirection(-1)

    self.next = vgui.Create("marauth.select.arrow", self)
    self.next:SetScreen(self)
    self.next:SetDirection(1)

    self.back = vgui.Create("marauth.select.link", self)
    self.back:SetCallback(function() self:OnReturn() end)

    self.delete = vgui.Create("marauth.select.link", self)
    self.delete:SetLink(marauth.language:Get("character.action.delete"), nil, MARAUTH_COLOR_ERROR)
    self.delete:SetCallback(function() self:OnDelete() end)

    self.play = vgui.Create("marauth.kit.action", self)
    self.play:SetAction(marauth.language:Get("character.action.play"))
    self.play:SetPrimary(true)
    self.play:SetCallback(function() self:OnPlay() end)

    self.slots = {}
    self.openTime = RealTime()
    self.bIntro = true

    self:Rebuild()
    self:Think()
end

--- Plays the opening and the leave: the corner links drop in, PLAY rises under the name and the chevrons close in from the screen edges, each fading up as it settles; leaving sends them back the way they came. Relays out every frame while anything is moving.
---@realm client
function PANEL:Think()
    if ( !self.bIntro and !self.leaveStart ) then return end

    local leave = self:GetLeave()
    local links = intro(self.openTime, INTRO_LINKS_AT) * ( 1 - leave )
    local play = intro(self.openTime, INTRO_PLAY_AT) * ( 1 - leave )
    local arrows = intro(self.openTime, INTRO_ARROWS_AT) * ( 1 - leave )

    self.introLinks, self.introPlay, self.introArrows = links, play, arrows

    self.back:SetAlpha(255 * links)
    self.delete:SetAlpha(255 * links)
    self.play:SetAlpha(255 * play)
    self.previous:SetAlpha(255 * arrows)
    self.next:SetAlpha(255 * arrows)

    self.bIntro = intro(self.openTime, INTRO_ARROWS_AT) < 1
    self:InvalidateLayout()
end

--- How far the screen has cleared on its way to the creator, eased, in [0, 1]; 0 while it is not leaving.
---@realm client
---@return number frac
function PANEL:GetLeave()
    if ( !self.leaveStart ) then return 0 end

    return kit.Ease(math.Clamp(( RealTime() - self.leaveStart ) / LEAVE_TIME, 0, 1))
end

--- Clears the screen, then calls `callback`: input stops, the figure slides out and everything else leaves the way it arrived.
---@realm client
---@param callback fun() Called once the screen has cleared.
function PANEL:Leave(callback)
    if ( self.leaveStart ) then return end

    self.leaveStart = RealTime()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self.stage:Leave()

    timer.Simple(LEAVE_TIME, function()
        if ( !IsValid(self) ) then return end

        callback()
    end)
end

--- Rebuilds the slot marks from the local player's character list and current slot limit, preserving the selected character across the rebuild when it still exists. Called on open and whenever a restore, create, delete or limit message lands.
---@realm client
function PANEL:Rebuild()
    for i = 1, #self.slots do
        if ( IsValid(self.slots[i]) ) then
            self.slots[i]:Remove()
        end
    end

    self.slots = {}

    local client = marauth.client
    local characters = client:GetCharacters()
    local limit = client:GetCharacterLimit()

    self.bLoading = !marauth.character:HasCharacterList()
    self.back:SetLink(marauth.language:Get(istable(client:GetCharacter()) and "character.action.backtogame" or "character.action.return"), "chevron-left")

    local slotCount = self.bLoading and 0 or math.max(limit, #characters)

    for i = 1, slotCount do
        local slot = self.marks:Add("marauth.select.slot")
        slot:SetScreen(self)
        slot:SetSlot(i, characters[i])

        self.slots[i] = slot
    end

    local bStepping = #characters > 1

    self.previous:SetVisible(bStepping)
    self.next:SetVisible(bStepping)
    self.marks:SetVisible(characters[1] != nil)
    self.stage:SetCreateVisible(!self.bLoading and characters[1] == nil)

    local target = self.selectedID and self:FindSlotByID(self.selectedID) or nil
    if ( !target ) then
        target = self:FindSlotByID(self:GetPreferredID())
    end

    self:SelectSlot(target or ( characters[1] and 1 or nil ))
    self:InvalidateLayout()
end

--- The id the screen highlights first: the character being played, otherwise the one played most recently.
---@realm client
---@return number|nil id
function PANEL:GetPreferredID()
    local active = marauth.client:GetCharacter()
    if ( istable(active) ) then return active:GetID() end

    local last = marauth.character:GetLastPlayed()

    return istable(last) and last:GetID() or nil
end

--- Returns the slot index currently holding the character with `id`, or nil when it isn't listed.
---@realm client
---@param id number|nil Character id.
---@return number|nil index
function PANEL:FindSlotByID(id)
    if ( !id ) then return nil end

    for i = 1, #self.slots do
        local character = self.slots[i].character
        if ( istable(character) and character:GetID() == id ) then return i end
    end

    return nil
end


--- Selects a slot and puts its character on the stage, sliding the figure the way the selection moved, and points PLAY and DELETE at them. Pass nil to clear the selection.
---@realm client
---@param index number|nil 1-based slot index.
---@param direction? number 1 or -1; worked out from the move when omitted.
function PANEL:SelectSlot(index, direction)
    local slot = index and self.slots[index] or nil
    local character = IsValid(slot) and slot.character or nil
    local bActive = IsValid(slot) and slot.bActive

    if ( !direction ) then
        direction = ( self.selectedIndex and index and index < self.selectedIndex ) and -1 or 1
    end

    self.selectedIndex = character and index or nil
    self.selectedID = character and character:GetID() or nil

    for i = 1, #self.slots do
        self.slots[i]:SetSelected(i == self.selectedIndex)
    end

    self.play:SetVisible(character != nil)
    self.play:SetAction(marauth.language:Get(bActive and "character.action.resume" or "character.action.play"))
    self.delete:SetVisible(character != nil and !bActive)
    self.stage:SetCharacter(character, bActive, direction)
end

--- Moves the selection to the next or previous occupied slot, wrapping at the ends.
---@realm client
---@param direction number 1 for forward, -1 for back.
function PANEL:StepSelection(direction)
    local count = #self.slots
    if ( count < 1 ) then return end

    local index = self.selectedIndex or 0

    for _ = 1, count do
        index = ( index - 1 + direction ) % count + 1

        if ( istable(self.slots[index].character) ) then
            if ( index == self.selectedIndex ) then return end

            self.slots[index]:PlayInterfaceSound(MARAUTH_SOUNDS_BUTTON_HOVER, 1)
            self:SelectSlot(index, direction)
            return
        end
    end
end

--- Opens the delete confirmation for the selected character.
---@realm client
function PANEL:OnDelete()
    local character = self:GetSelectedCharacter()
    if ( !istable(character) ) then return end

    marauth.character.OpenDeleteDialog(character)
end

--- Returns the currently highlighted character, or nil when nothing is selected.
---@realm client
---@return table|nil character
function PANEL:GetSelectedCharacter()
    if ( !self.selectedIndex ) then return nil end

    local slot = self.slots[self.selectedIndex]

    return IsValid(slot) and slot.character or nil
end

--- Plays the highlighted character.
---@realm client
function PANEL:OnPlay()
    marauth.character:RequestPlay(self:GetSelectedCharacter())
end

--- Leaves the selection screen. Opened before spawning there is nothing behind the menu, so it steps back to the landing screen; opened mid-session the player has a world to go back to, so it dismisses the menu entirely.
---@realm client
function PANEL:OnReturn()
    local root = self:GetParent()
    if ( !IsValid(root) ) then return end

    if ( marauth.client:GetCharacter() and root.Close ) then
        root:Close()
        return
    end

    if ( !root.ShowSplash ) then return end

    root:ShowSplash()
end

--- Opens the creator once the screen has cleared, refusing once every slot is spoken for.
---@realm client
function PANEL:OpenCreator()
    if ( #marauth.client:GetCharacters() >= marauth.client:GetCharacterLimit() ) then
        marauth.client:EmitSound("buttons/button10.wav", 75, 100, 0.4)
        marauth.client:Notify(marauth.character:GetSlotsFullMessage(marauth.client), MARAUTH_TYPE_NOTICE)
        return
    end

    local root = self:GetParent()
    if ( !IsValid(root) or !root.ShowCreate ) then return end

    self:Leave(function()
        if ( !IsValid(root) ) then return end

        root:ShowCreate()
    end)
end

--- Keyboard handling forwarded by the menu root: the arrows, A/D and W/S step through the roster, Enter plays and Delete asks to delete. Swallowed while the screen is leaving.
---@realm client
---@param key number The key code pressed.
---@return boolean bHandled
function PANEL:OnMenuKey(key)
    if ( self.leaveStart ) then return true end

    if ( key == KEY_LEFT or key == KEY_A or key == KEY_UP or key == KEY_W ) then
        self:StepSelection(-1)
        return true
    end

    if ( key == KEY_RIGHT or key == KEY_D or key == KEY_DOWN or key == KEY_S ) then
        self:StepSelection(1)
        return true
    end

    if ( key == KEY_ENTER or key == KEY_PAD_ENTER ) then
        self:OnPlay()
        return true
    end

    if ( key == KEY_DELETE ) then
        local character = self:GetSelectedCharacter()
        local active = marauth.client:GetCharacter()

        if ( istable(character) and !( istable(active) and active:GetID() == character:GetID() ) ) then
            marauth.character.OpenDeleteDialog(character)
        end

        return true
    end

    return false
end

--- Escape steps back the same way the back link does.
---@realm client
function PANEL:OnMenuEscape()
    if ( self.leaveStart ) then return end

    self:OnReturn()
end

--- Gives the stage the whole screen, centres PLAY and the slot marks along the foot, sets the chevrons at the screen edges and RETURN and DELETE in the top corners.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    local margin = ScreenScale(24)
    local top = ScreenScale(16)
    local playWide, playTall = ScreenScale(56), ScreenScale(12)
    local markWide, markTall = ScreenScale(12), ScreenScale(8)
    local arrowSize = ScreenScale(16)
    local count = #self.slots
    local linkDrop = math.floor(( 1 - ( self.introLinks or 1 ) ) * -ScreenScale(4))
    local playRise = math.floor(( 1 - ( self.introPlay or 1 ) ) * ScreenScale(6))
    local arrowShift = math.floor(( 1 - ( self.introArrows or 1 ) ) * ScreenScale(10))

    self.stage:SetPos(0, 0)
    self.stage:SetSize(width, height)

    self.back:SetPos(margin, top + linkDrop)
    self.delete:SetPos(width - margin - self.delete:GetWide(), top + linkDrop)

    self.play:SetSize(playWide, playTall)
    self.play:SetPos(math.floor(( width - playWide ) / 2), height - ScreenScale(PLAY_RISE) + playRise)

    self.marks:SetSize(markWide * count, markTall)
    self.marks:SetPos(math.floor(( width - markWide * count ) / 2), math.floor(height - ScreenScale(MARKS_RISE) - markTall / 2))

    for i = 1, count do
        self.slots[i]:SetPos(( i - 1 ) * markWide, 0)
        self.slots[i]:SetSize(markWide, markTall)
    end

    self.previous:SetSize(arrowSize, arrowSize)
    self.previous:SetPos(margin - arrowShift, math.floor(height * 0.45 - arrowSize / 2))

    self.next:SetSize(arrowSize, arrowSize)
    self.next:SetPos(width - margin - arrowSize + arrowShift, math.floor(height * 0.45 - arrowSize / 2))
end

vgui.Register("marauth.main.select", PANEL, "EditablePanel")
