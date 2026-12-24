---@class marauth.performance
--- Performance mode: lighter settings that addons and the schema register in parts, offered once a session to a player whose frame rate stays low while they play. The framework only measures and asks; every part decides for itself what it turns down.
---@field parts table<string, table> Registered parts keyed by id, each `{ id, label, order, Apply, IsApplied }`.
---@field state table This session's measurement: frame and time totals for the running window, low windows in a row, the last low rate, health tracking and whether the offer is due or done.
marauth.performance = marauth.performance or {}
marauth.performance.parts = marauth.performance.parts or {}
marauth.performance.state = marauth.performance.state or { frames = 0, time = 0, lowWindows = 0 }

--- Frames per second below which a measured window counts as low.
local LOW_FPS = 30
--- Seconds of play measured per window.
local WINDOW = 15
--- Low windows in a row before the offer becomes due.
local LOW_WINDOWS = 3
--- Seconds after a character loads before frames are counted, so the hitches of loading in are not mistaken for a slow machine.
local WARMUP = 45
--- Longest frame, in seconds, still counted. Anything longer is a hitch or a load rather than the steady frame rate.
local MAX_FRAME = 1
--- Seconds without losing health before the offer may open, so it never lands in the middle of a fight.
local CALM = 15
--- Door classes whose client physics shadow the engine leaves awake for good. On a map with a few hundred doors these cost tens of milliseconds a frame on a weak CPU.
local SHADOW_DOOR_CLASSES = {
    ["prop_door_rotating"] = true,
    ["func_door"] = true,
    ["func_door_rotating"] = true,
}
--- Doors checked per frame. The sweep walks the list a few doors at a time so it never costs a frame of its own.
local DOORS_PER_FRAME = 4

local cvFpsMax

--- Registers one part of performance mode. Registering the same id again replaces it, so a file can register again when it reloads.
---@realm client
---@param id string Unique id of the part.
---@param data table `label` (what it turns down, as a short lowercase phrase for the offer), `order` (optional sort key, lower first), `Apply` (switches it on), `IsApplied` (whether it already is).
function marauth.performance:Register(id, data)
    if ( !isstring(id) or id == "" or !istable(data) ) then return end
    if ( !isstring(data.label) or !isfunction(data.Apply) or !isfunction(data.IsApplied) ) then return end

    self.parts[id] = {
        id = id,
        label = data.label,
        order = tonumber(data.order) or 100,
        Apply = data.Apply,
        IsApplied = data.IsApplied,
    }
end

--- Removes a registered part.
---@realm client
---@param id string
function marauth.performance:Unregister(id)
    self.parts[id] = nil
end

--- Orders parts by their sort key, then by id.
---@param a table
---@param b table
---@return boolean
local function SortParts(a, b)
    if ( a.order != b.order ) then return a.order < b.order end

    return a.id < b.id
end

--- Returns the parts that are not switched on yet, in order.
---@realm client
---@return table pending Array of parts.
function marauth.performance:GetPending()
    local pending = {}

    for _, part in pairs(self.parts) do
        if ( !part.IsApplied() ) then
            pending[#pending + 1] = part
        end
    end

    table.sort(pending, SortParts)

    return pending
end

--- Whether every registered part is already switched on; also true when nothing is registered.
---@realm client
---@return boolean bApplied
function marauth.performance:IsApplied()
    return #self:GetPending() == 0
end

--- Switches on every part that is not on yet.
---@realm client
function marauth.performance:Apply()
    local pending = self:GetPending()

    for i = 1, #pending do
        pending[i].Apply()
    end

    hook.Run("OnPerformanceModeApplied", pending)
end

--- Joins translated labels into one phrase in the active language: "a", "a and b", "a, b and c".
---@param labels table
---@return string
local function JoinLabels(labels)
    local count = #labels
    if ( count <= 1 ) then return labels[1] or "" end

    local joined = marauth.language:Get("performance.list.and", labels[count - 1], labels[count])
    for i = count - 2, 1, -1 do
        joined = marauth.language:Get("performance.list.comma", labels[i], joined)
    end

    return joined
end

--- Whether the frame rate right now says anything about the machine: the game has focus, no menu or cursor is up, the character is alive and in the world, and no frame cap at or near the threshold is holding it down.
---@realm client
---@param client Player
---@return boolean bMeasurable
function marauth.performance:CanMeasure(client)
    if ( !system.HasFocus() or vgui.CursorVisible() or gui.IsGameUIVisible() ) then return false end
    if ( !client:Alive() or marauth.spawn:IsOpen() ) then return false end

    cvFpsMax = cvFpsMax or GetConVar("fps_max")

    local cap = cvFpsMax and cvFpsMax:GetFloat() or 0
    if ( cap > 0 and cap < LOW_FPS + 5 ) then return false end

    return true
end

--- Adds one frame to the running window and, when the window is full, decides whether it was low.
---@realm client
---@param frameTime number Real length of the frame in seconds.
function marauth.performance:Sample(frameTime)
    if ( frameTime <= 0 or frameTime > MAX_FRAME ) then return end

    local state = self.state
    state.frames = state.frames + 1
    state.time = state.time + frameTime

    if ( state.time < WINDOW ) then return end

    local fps = state.frames / state.time
    state.frames, state.time = 0, 0

    if ( fps >= LOW_FPS ) then
        state.lowWindows = 0

        return
    end

    state.lowWindows = state.lowWindows + 1
    state.lowFPS = fps

    if ( state.lowWindows >= LOW_WINDOWS ) then
        state.bDue = true
    end
end

--- Remembers when the character last lost health, so the offer waits for a quiet moment.
---@realm client
---@param client Player
---@param now number Current RealTime().
function marauth.performance:TrackHealth(client, now)
    local state = self.state
    local health = client:Health()

    if ( state.health and health < state.health ) then
        state.lastHurt = now
    end

    state.health = health
end

--- Starts measuring afresh after the local character loads, once the warm-up has passed.
---@realm client
---@param client Player
function marauth.performance:OnCharacterLoaded(client)
    if ( client != marauth.client ) then return end

    local state = self.state
    state.readyAt = RealTime() + WARMUP
    state.frames, state.time, state.lowWindows = 0, 0, 0
end

--- Opens the offer once it is due and the moment is quiet: no menu up and no damage taken for a while. Does nothing more this session once the offer has opened, and gives up quietly when every part is already on.
---@realm client
---@param client Player
---@param now number Current RealTime().
function marauth.performance:TryOffer(client, now)
    local state = self.state

    if ( self:IsApplied() ) then
        state.bDone = true

        return
    end

    if ( !self:CanMeasure(client) ) then return end
    if ( now - ( state.lastHurt or -math.huge ) < CALM ) then return end

    state.bDone = true
    self:Offer(state.lowFPS or LOW_FPS)
end

--- Per-frame driver: waits out the warm-up, counts playing frames, and opens the offer when the frame rate has stayed low.
---@realm client
function marauth.performance:Think()
    local state = self.state
    if ( state.bDone or !marauth.option:Get("performance.offer", true) ) then return end

    local client = marauth.client
    if ( !IsValid(client) or !client:GetCharacter() ) then return end

    local now = RealTime()
    state.readyAt = state.readyAt or now + WARMUP

    self:TrackHealth(client, now)

    if ( state.bDue ) then
        self:TryOffer(client, now)

        return
    end

    if ( now < state.readyAt or !self:CanMeasure(client) ) then return end

    self:Sample(RealFrameTime())
end

--- Remembers a door whose physics shadow the sweep should put to sleep.
---@realm client
---@param entity Entity
function marauth.performance:TrackDoor(entity)
    if ( !IsValid(entity) or !SHADOW_DOOR_CLASSES[entity:GetClass()] ) then return end

    self.doors = self.doors or {}
    self.doorAngles = self.doorAngles or {}

    if ( self.doorAngles[entity] != nil ) then return end

    self.doors[#self.doors + 1] = entity
    self.doorAngles[entity] = false
end

--- Checks the next few doors and puts the physics shadow of each one that has not turned since its last check to sleep. Player movement traces use the door's collision model, not its shadow, so a sleeping shadow changes nothing a player can feel.
---@realm client
function marauth.performance:SweepDoors()
    if ( !self.bDoorsSeeded ) then
        self.bDoorsSeeded = true

        for class in pairs(SHADOW_DOOR_CLASSES) do
            for _, entity in ipairs(ents.FindByClass(class)) do
                self:TrackDoor(entity)
            end
        end
    end

    local doors = self.doors
    local angles = self.doorAngles
    if ( !doors ) then return end

    for _ = 1, math.min(DOORS_PER_FRAME, #doors) do
        local index = (self.doorCursor or 0) % #doors + 1
        local entity = doors[index]

        if ( !IsValid(entity) ) then
            doors[index] = doors[#doors]
            doors[#doors] = nil
            angles[entity] = nil
            self.doorCursor = index - 1

            if ( #doors == 0 ) then break end

            continue
        end

        self.doorCursor = index

        local current = entity:GetAngles()
        local physics = entity:GetPhysicsObject()

        if ( angles[entity] == current and IsValid(physics) and !physics:IsAsleep() ) then
            physics:Sleep()
        end

        angles[entity] = current
    end
end

--- Asks the player whether to switch performance mode on. Accepting applies every pending part; declining stops the offer for good, and it can be turned back on in the Settings tab. Closing the dialog any other way only skips it for this session.
---@realm client
---@param fps number The frame rate measured, for the message.
---@return Panel|nil modal
function marauth.performance:Offer(fps)
    local pending = self:GetPending()
    if ( #pending == 0 ) then return end

    local labels = {}
    for i = 1, #pending do
        labels[i] = marauth.language:Translate(pending[i].label)
    end

    local kit = marauth.kit
    local body = marauth.language:Get("performance.offer.body", math.floor(fps + 0.5), JoinLabels(labels))
    local wide = math.min(ScreenScale(190), ScrW() * 0.9)
    local lines = kit.WrapText(body, "marauth.kit.body", wide - ScreenScale(16))
    local _, lineTall = kit.TextSize("A", "marauth.kit.body")

    local modal = kit.Modal(marauth.language:Get("performance.offer.title"), wide, ScreenScale(46) + math.max(1, #lines) * lineTall)
    kit.Body(modal, body, MARAUTH_COLOR_WHITE_70)

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(11))

    local keep = kit.Action(row, marauth.language:Get("performance.offer.keep"), function()
        modal:Close()
        marauth.option:Set("performance.offer", false)
        marauth.notifications:Add(marauth.language:Get("performance.notice.later"), 6, MARAUTH_TYPE_NOTICE)
    end)

    keep:Dock(LEFT)
    keep:DockMargin(0, 0, ScreenScale(3), 0)

    local accept = kit.Action(row, marauth.language:Get("performance.offer.accept"), function()
        modal:Close()
        marauth.option:Set("performance.offer", false)
        marauth.performance:Apply()
        marauth.notifications:Add(marauth.language:Get("performance.notice.on"), 6, MARAUTH_TYPE_SUCCESS)
    end, { bPrimary = true })

    accept:Dock(FILL)

    row.PerformLayout = function(_, width)
        keep:SetWide(math.floor(width * 0.4))
    end

    surface.PlaySound("buttons/button17.wav")

    return modal
end
