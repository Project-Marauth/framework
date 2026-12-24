--- Client half of the puzzle service: the sphere a puzzle is played on, hung in the air where the player opened it, the cursor that follows the player's aim over it, and the batching of moves to the server. A type draws itself through the frame helpers here and never touches the engine's renderer directly.
---@realm client
marauth.puzzle = marauth.puzzle or {}

-- Sphere size in units (about 38 cm across) and how far in front of the eyes it is hung when it opens.
local SPHERE_RADIUS = 7.5
local SPHERE_DISTANCE = 21

-- Radians the sphere turns per pixel of mouse travel while the right button is held.
local ROTATE_SENSITIVITY = 0.003

-- How far round the side the cursor may go before the sphere must be turned instead.
local CURSOR_FRONT = 0.15

-- Seconds between two batches of moves.
local FLUSH_INTERVAL = 0.1
local MAX_MOVES = 16

local SOUND_OPEN = "buttons/combine_button7.wav"
local SOUND_SOLVED = "buttons/combine_button1.wav"
local SOUND_FAILED = "buttons/combine_button_locked.wav"
local SOUND_MISTAKE = "buttons/combine_button2.wav"
local SOUND_COUNTDOWN = "buttons/blip1.wav"

-- Seconds a solved puzzle stays up in full before it goes.
local SHOWCASE_TIME = 3

-- Seconds left on a hack from which every second is counted down as feedback.
local COUNTDOWN_FROM = 10

-- Alarm level past which a hack warns that it is close to going off.
local ALARM_WARN = 0.66

-- Gap between two entries of the legend and between an entry's icon and its words, in ScreenScaleH units.
local LEGEND_GAP = 14
local LEGEND_ICON = 5

marauth.fonts:Create("marauth.puzzle.hint", "DIN Pro Medium", 10)
marauth.fonts:Create("marauth.puzzle.status", "DIN Pro Light", 8)
marauth.fonts:Create("marauth.puzzle.legend", "DIN Pro Medium", 7)

local vector = marauth.puzzle.vector

--- Converts a sphere-space table to an engine vector.
---@param a table
---@return Vector
local function toVector(a)
    return Vector(a[1], a[2], a[3])
end

--- Converts an engine vector to a sphere-space table.
---@param v Vector
---@return table
local function fromVector(v)
    return { v.x, v.y, v.z }
end

marauth.puzzle.frame = marauth.puzzle.frame or {}

local FRAME = marauth.puzzle.frame
FRAME.__index = FRAME

--- Returns the world position of a sphere-space direction, `lift` times the radius from the centre (1 when omitted).
---@param direction table
---@param lift? number
---@return Vector position
function FRAME:ToWorld(direction, lift)
    local basis = self.session.basis
    local scale = self.radius * ( lift or 1 )

    return self.center + ( basis[1] * direction[1] + basis[2] * direction[2] + basis[3] * direction[3] ) * scale
end

--- Returns the sphere-space direction of a world direction.
---@param worldDirection Vector
---@return table direction
function FRAME:ToLocal(worldDirection)
    local basis = self.session.basis

    return { worldDirection:Dot(basis[1]), worldDirection:Dot(basis[2]), worldDirection:Dot(basis[3]) }
end

--- Returns how squarely a direction faces the player, from -1 (behind) to 1.
---@param direction table
---@return number facing
function FRAME:Facing(direction)
    local basis = self.session.basis
    local world = basis[1] * direction[1] + basis[2] * direction[2] + basis[3] * direction[3]

    return world:Dot(self.toEye)
end

--- Queues a move for the next batch to the server.
---@param move table A move in the type's own shape.
function FRAME:Send(move)
    local queue = self.session.queue
    queue[#queue + 1] = move
end

--- Asks the tool for its button press with the next batch, for a deliberate action such as grabbing or dropping, and sends the action out as feedback.
---@param event? string The feedback event, such as "grab", "drop" or "set". Defaults to "press".
---@param data? table Feedback data; see `marauth.puzzle:Feedback`.
function FRAME:Press(event, data)
    self.session.input = "press"
    marauth.puzzle:Feedback(self.session, event or "press", data)
end

--- Sends something the player should notice as feedback, for the schema to dress with its own sounds and effects.
---@param event string
---@param data? table See `marauth.puzzle:Feedback`.
function FRAME:Feedback(event, data)
    marauth.puzzle:Feedback(self.session, event, data)
end

--- Sends `hover` as feedback when the aim comes onto something new, and `unhover` when it leaves everything. Call it every frame from `Input` with what is under the aim.
---@param key any A value naming what is aimed at, such as a piece's index; nil when nothing is.
---@param data? table Feedback data, such as `direction`.
function FRAME:Hover(key, data)
    local session = self.session
    if ( session.hovered == key ) then return end

    local bHad = session.hovered != nil
    session.hovered = key

    if ( key != nil ) then
        marauth.puzzle:Feedback(session, "hover", data)
    elseif ( bHad ) then
        marauth.puzzle:Feedback(session, "unhover", data)
    end
end

--- Asks the tool for its run of button input with the next batch, for a stretch of steady work such as dragging. A press already asked for wins.
function FRAME:Input()
    self.session.input = self.session.input or "input"
end

--- Sends a moment of a session out as feedback through the `OnPuzzleFeedback(session, event, data)` hook, so a schema can play its own sounds and effects for it. When no listener returns true, `data.sound` plays as the plain default.
---
--- The service sends `open`, `close`, `solved`, `failed`, `mistake`, `warn` (the alarm passing two thirds), `alarm` (with `alarm`, whenever it changes) and `countdown` (with `remaining`, each of a hack's last seconds). Types send `hover` and `unhover` through `FRAME:Hover`, `grab`, `drop`, `set`, `refused`, `reset`, `progress` (with `count` and `total`), `lost` (with `count` and `total`), `reveal`, `signal` (with `level`), and wire routing's `scan` and `discover` (with `count`).
---@realm client
---@param session table The open session.
---@param event string
---@param data? table `direction` on the sphere, `sound` and `pitch` for the default, and anything the event carries.
function marauth.puzzle:Feedback(session, event, data)
    data = data or {}

    if ( hook.Run("OnPuzzleFeedback", session, event, data) == true or !data.sound ) then return end

    if ( data.pitch ) then
        LocalPlayer():EmitSound(data.sound, 60, data.pitch, 0.5)
    else
        surface.PlaySound(data.sound)
    end
end

--- Returns the open session on this client, if any.
---@realm client
---@return table|nil session
function marauth.puzzle:GetActive()
    return self.active
end

--- Opens a session the server started: hangs the sphere in front of the player, facing them, where it stays while they walk round it.
---@realm client
---@param payload table The `puzzle.open` payload.
function marauth.puzzle:Open(payload)
    local definition = self:GetType(payload.type)
    if ( !definition ) then
        local payloadValue = { token = payload.token }

        net.Start("marauth.puzzle.cancel")
            net.WriteTable(payloadValue)
        net.SendToServer()

        return
    end

    local client = LocalPlayer()
    local angles = client:EyeAngles()
    angles.r = 0

    self.active = {
        token = payload.token,
        typeID = payload.type,
        definition = definition,
        view = payload.view or {},
        mode = payload.mode,
        tier = payload.tier,
        entity = payload.entity,
        startedAt = tonumber(payload.startedAt) or CurTime(),
        openedAt = RealTime(),
        deadline = payload.deadline,
        alarm = tonumber(payload.alarm) or 0,
        mistakes = tonumber(payload.mistakes) or 0,
        surface = istable(payload.surface) and payload.surface or nil,
        basis = { -angles:Forward(), angles:Right(), angles:Up() },
        cursor = { 1, 0, 0 },
        queue = {},
        lastFlush = 0,
        center = client:EyePos() + angles:Forward() * SPHERE_DISTANCE,
    }

    self:FinishShowcase(true)
    self.closing = nil

    if ( isfunction(definition.OnOpen) ) then
        definition:OnOpen(self.active.view, self:GetFrame())
    end

    self:Feedback(self.active, "open", { sound = SOUND_OPEN })
    hook.Run("OnPuzzleOpened", self.active)
end

--- Closes the open session after the server closed it, and says why.
---@realm client
---@param payload table The `puzzle.close` payload.
function marauth.puzzle:Close(payload)
    local active = self.active
    if ( !active or active.token != payload.token ) then return end

    self.active = nil

    local reason = payload.reason
    local bSolved = reason == MARAUTH_PUZZLE_REASON_SOLVED
    if ( bSolved ) then
        active.view.bComplete = true
        self.closing = { session = active, bSolved = true, at = RealTime() + SHOWCASE_TIME, showUntil = RealTime() + SHOWCASE_TIME, reason = reason, bPendingClose = true }
    elseif ( active.definition.bSphere and ( reason == MARAUTH_PUZZLE_REASON_ALARM or reason == MARAUTH_PUZZLE_REASON_TIMEOUT ) ) then
        self.closing = { session = active, bSolved = false, at = RealTime() }
    end

    if ( bSolved ) then
        self:Feedback(active, "solved", { sound = SOUND_SOLVED, reason = reason })
    elseif ( reason == MARAUTH_PUZZLE_REASON_ALARM or reason == MARAUTH_PUZZLE_REASON_TIMEOUT ) then
        self:Feedback(active, "failed", { sound = SOUND_FAILED, reason = reason })
        LocalPlayer():Notify(self:GetReasonMessage(reason), MARAUTH_TYPE_ALERT)
    elseif ( reason == MARAUTH_PUZZLE_REASON_TOO_FAR or reason == MARAUTH_PUZZLE_REASON_PAUSED ) then
        LocalPlayer():Notify(self:GetReasonMessage(MARAUTH_PUZZLE_REASON_PAUSED))
    end

    if ( !bSolved ) then
        self:Feedback(active, "close", { reason = reason })
    end

    hook.Run("OnPuzzleClosed", active, reason)
end

--- Applies what the server sent back after a batch of moves, and sends out a mistake it counted and an alarm close to going off as feedback.
---@realm client
---@param payload table The `puzzle.update` payload.
function marauth.puzzle:Update(payload)
    local active = self.active
    if ( !active or active.token != payload.token ) then return end

    local alarmBefore = active.alarm
    active.alarm = tonumber(payload.alarm) or active.alarm

    local mistakes = tonumber(payload.mistakes) or active.mistakes
    if ( mistakes > active.mistakes ) then
        active.flashAt = RealTime()
        self:Feedback(active, "mistake", { sound = SOUND_MISTAKE, count = mistakes, alarm = active.alarm })
    end

    active.mistakes = mistakes

    if ( active.alarm != alarmBefore ) then
        self:Feedback(active, "alarm", { alarm = active.alarm })
    end

    if ( alarmBefore < ALARM_WARN and active.alarm >= ALARM_WARN ) then
        self:Feedback(active, "warn", { alarm = active.alarm })
    end

    local definition = active.definition
    if ( !isfunction(definition.OnUpdate) or !istable(payload.updates) ) then return end

    for _, update in ipairs(payload.updates) do
        definition:OnUpdate(active.view, update, self:GetFrame())
    end
end

--- Asks the server to close the open session.
---@realm client
function marauth.puzzle:Cancel()
    local active = self.active
    if ( !active ) then return end

    local payload = { token = active.token }

    net.Start("marauth.puzzle.cancel")
        net.WriteTable(payload)
    net.SendToServer()
end

--- Builds this frame's helper for a session: where the sphere is, which way the player looks at it, the cursor and the mouse buttons.
---@realm client
---@param session? table The session to build it for; the open one when omitted.
---@return table|nil frame
function marauth.puzzle:GetFrame(session)
    local active = session or self.active
    if ( !active ) then return nil end

    local frame = active.frame or setmetatable({ session = active }, FRAME)
    active.frame = frame

    frame.center = active.center
    frame.radius = SPHERE_RADIUS
    frame.baseRadius = SPHERE_RADIUS
    frame.age = RealTime() - active.openedAt
    frame.viewRight = EyeAngles():Right()
    frame.viewUp = EyeAngles():Up()
    frame.surface = active.surface
    frame.eye = EyePos()
    frame.aim = LocalPlayer():GetAimVector()
    frame.toEye = ( EyePos() - active.center ):GetNormalized()
    frame.eyeLocal = frame:ToLocal(( frame.eye - active.center ) / SPHERE_RADIUS)
    frame.aimLocal = frame:ToLocal(frame.aim)
    frame.wheel = active.wheel or 0
    frame.time = CurTime() - active.startedAt
    frame.cursor = active.cursor
    frame.bLeftDown = active.bLeftDown
    frame.bLeftPressed = active.bLeftPressed
    frame.bLeftReleased = active.bLeftReleased

    return frame
end

--- Puts the cursor where the player's aim meets the sphere. An aim that misses it holds the cursor on the edge nearest the aim, and the cursor never goes round the side the player cannot see.
---@realm client
---@param active table
function marauth.puzzle:AimCursor(active)
    local frame = self:GetFrame()
    local offset = frame.eye - active.center
    local along = offset:Dot(frame.aim)
    local gap = along * along - ( offset:LengthSqr() - SPHERE_RADIUS * SPHERE_RADIUS )

    local point

    if ( gap >= 0 ) then
        point = frame.eye + frame.aim * ( -along - math.sqrt(gap) )
    else
        point = frame.eye + frame.aim * -along
    end

    local direction = fromVector(( point - active.center ):GetNormalized())
    local toEye = fromVector(frame.toEye)
    local facing = vector.Dot(direction, toEye)
    if ( facing < CURSOR_FRONT ) then
        local side = vector.Normalize({
            direction[1] - toEye[1] * facing,
            direction[2] - toEye[2] * facing,
            direction[3] - toEye[3] * facing,
        }) or toEye

        local spread = math.sqrt(1 - CURSOR_FRONT * CURSOR_FRONT)
        direction = {
            toEye[1] * CURSOR_FRONT + side[1] * spread,
            toEye[2] * CURSOR_FRONT + side[2] * spread,
            toEye[3] * CURSOR_FRONT + side[3] * spread,
        }
    end

    active.cursor = vector.Normalize(frame:ToLocal(toVector(direction))) or active.cursor
end

--- Turns the whole sphere under the mouse, as a trackball.
---@realm client
---@param active table
---@param dx number
---@param dy number
function marauth.puzzle:RotateSphere(active, dx, dy)
    local angles = EyeAngles()
    local up = fromVector(angles:Up())
    local right = fromVector(angles:Right())

    for i = 1, 3 do
        local axis = fromVector(active.basis[i])
        axis = vector.Rotate(axis, up, dx * ROTATE_SENSITIVITY)
        axis = vector.Rotate(axis, right, dy * ROTATE_SENSITIVITY)
        active.basis[i] = toVector(vector.Normalize(axis) or axis)
    end
end

--- Turns the sphere while the right button is held, holding the view still. Otherwise the mouse looks round as usual and the cursor follows the aim. Returns true to keep the engine from turning the view.
---@realm client
---@param command CUserCmd
---@param dx number
---@param dy number
---@param angles Angle
---@return boolean|nil bHandled
function marauth.puzzle:InputMouseApply(command, dx, dy, angles)
    local active = self.active
    if ( !active or !active.definition.bSphere ) then return end

    if ( !input.IsMouseDown(MOUSE_RIGHT) or vgui.CursorVisible() ) then return end

    self:RotateSphere(active, dx, dy)
    command:SetViewAngles(angles)

    return true
end

--- Keeps the fire keys from reaching the tool while a sphere is open, so clicks only play the puzzle.
---@realm client
---@param command CUserCmd
function marauth.puzzle:CreateMove(command)
    local active = self.active
    if ( !active or !active.definition.bSphere ) then return end

    command:RemoveKey(IN_ATTACK)
    command:RemoveKey(IN_ATTACK2)
end

--- Swallows the scroll wheel while a sphere is open, so a stray scroll does not switch weapons and close the puzzle, and keeps count of its notches for the type to read as `frame.wheel`. Returns true to swallow the bind.
---@realm client
---@param bind string
---@param bPressed boolean
---@return boolean|nil bHandled
function marauth.puzzle:PlayerBindPress(bind, bPressed)
    local active = self.active
    if ( !active or !active.definition.bSphere or !bPressed ) then return end

    if ( bind != "invprev" and bind != "invnext" ) then return end

    active.wheel = ( active.wheel or 0 ) + ( bind == "invprev" and 1 or -1 )

    return true
end

--- Runs the open session once a frame: moves the cursor to the aim, reads the left button's edges, lets the type turn input into moves and sends a batch when it is due.
---@realm client
function marauth.puzzle:Think()
    self:FinishShowcase()

    local active = self.active
    if ( !active ) then return end

    if ( active.definition.bSphere ) then
        self:AimCursor(active)
    end

    self:Countdown(active)

    local bDown = input.IsMouseDown(MOUSE_LEFT) and !gui.IsGameUIVisible() and !vgui.CursorVisible()
    active.bLeftPressed = bDown and !active.bLeftDown
    active.bLeftReleased = !bDown and active.bLeftDown
    active.bLeftDown = bDown

    local definition = active.definition
    if ( isfunction(definition.Input) ) then
        definition:Input(active.view, self:GetFrame())
    end

    active.wheel = 0

    if ( ( #active.queue == 0 and !active.input ) or RealTime() - active.lastFlush < FLUSH_INTERVAL ) then return end

    local moves = {}
    for i = 1, math.min(#active.queue, MAX_MOVES) do
        moves[i] = active.queue[i]
    end

    for _ = 1, #moves do
        table.remove(active.queue, 1)
    end

    active.lastFlush = RealTime()

    local payload = { token = active.token, moves = moves, input = active.input }

    net.Start("marauth.puzzle.move")
        net.WriteTable(payload)
    net.SendToServer()

    active.input = nil
end

--- Counts a hack's last seconds down as feedback, once each.
---@realm client
---@param active table
function marauth.puzzle:Countdown(active)
    if ( active.mode != MARAUTH_PUZZLE_MODE_HACK or !active.deadline ) then return end

    local remaining = math.ceil(active.deadline - CurTime())
    if ( remaining > COUNTDOWN_FROM or remaining < 1 or remaining == active.counted ) then return end

    active.counted = remaining
    self:Feedback(active, "countdown", { sound = SOUND_COUNTDOWN, remaining = remaining })
end

--- Sends the delayed `close` of a solved puzzle once it has been shown in full, and lets go of a solved surface puzzle then. A sphere goes on to play its ending.
---@realm client
---@param bNow? boolean Finish at once, as when another puzzle opens.
function marauth.puzzle:FinishShowcase(bNow)
    local closing = self.closing
    if ( !closing or !closing.bPendingClose or ( !bNow and RealTime() < closing.showUntil ) ) then return end

    closing.bPendingClose = nil
    self:Feedback(closing.session, "close", { reason = closing.reason })

    if ( !closing.session.definition.bSphere ) then
        self.closing = nil
    end
end

--- Returns whether a solved puzzle is still being shown in full.
---@realm client
---@return boolean bShowing
function marauth.puzzle:IsShowcasing()
    local closing = self.closing

    return closing != nil and closing.showUntil != nil and RealTime() < closing.showUntil
end

--- Draws a type played on a device's own surface after the view model, so neither the wall it is on nor the tool in hand covers it, and a solved one in full for a moment after it closes. A type whose drawing fails is reported once.
---@realm client
function marauth.puzzle:DrawSurface()
    local active = self.active
    if ( !active and self:IsShowcasing() ) then
        active = self.closing.session
    end

    if ( !active or active.definition.bSphere ) then return end

    cam.Start3D()
    cam.IgnoreZ(true)
    render.SetColorMaterial()

    local bDrawn, result = pcall(active.definition.Draw, active.definition, active.view, self:GetFrame(active))

    cam.IgnoreZ(false)
    cam.End3D()

    if ( !bDrawn and self.drawError != result ) then
        self.drawError = result
        marauth.util:PrintError("The puzzle surface failed to draw: " .. tostring(result))
    end
end

--- Draws the hologram after the view model, so neither the world nor the tool in hand covers it: the open session's sphere and pieces, a solved one in full for a moment after it closes, or the ending of the one that just closed. A type whose drawing fails is reported once and never leaves the 3D view open.
---@realm client
function marauth.puzzle:Draw()
    local active = self.active
    local closing = self.closing
    if ( active and !active.definition.bSphere ) then return end
    if ( !active and ( !closing or !closing.session.definition.bSphere ) ) then return end

    cam.Start3D()
    cam.IgnoreZ(true)

    local bDrawn, result

    if ( active ) then
        bDrawn, result = pcall(self.DrawHologram, self, self:GetFrame(active))
    elseif ( self:IsShowcasing() ) then
        bDrawn, result = pcall(self.DrawHologram, self, self:GetFrame(closing.session))
        result = bDrawn and true or result
    else
        bDrawn, result = pcall(self.DrawEnding, self, self:GetFrame(closing.session), closing)

        if ( !bDrawn or !result ) then
            self.closing = nil
        end
    end

    cam.IgnoreZ(false)
    cam.End3D()

    if ( !bDrawn and self.drawError != result ) then
        self.drawError = result
        marauth.util:PrintError("The puzzle hologram failed to draw: " .. tostring(result))
    end
end

--- Paints a type's legend in one centred row: each entry the glyph a piece carries on the hologram, in its colour, and what that piece is for.
---@realm client
---@param legend? table List of `{ glyph, color, text }`, the colour a `frame.colors` name.
---@param x number Centre X.
---@param y number Centre Y of the row.
---@return number bottom Where the row ends, or `y` when there is none.
function marauth.puzzle:DrawLegend(legend, x, y)
    if ( !istable(legend) or legend[1] == nil ) then return y end

    local font = "marauth.puzzle.legend"
    local icon = ScreenScaleH(LEGEND_ICON)
    local gap = ScreenScaleH(LEGEND_GAP)
    local colors = marauth.puzzle.frame.colors

    surface.SetFont(font)

    local total = 0
    local widths = {}
    local labels = {}

    for i, entry in ipairs(legend) do
        labels[i] = marauth.typography.Upper(marauth.language:Translate(entry[3] or ""))
        widths[i] = icon * 2.6 + surface.GetTextSize(labels[i])
        total = total + widths[i] + ( i > 1 and gap or 0 )
    end

    local cursor = x - total * 0.5

    for i, entry in ipairs(legend) do
        local color = colors[entry[2]] or MARAUTH_COLOR_WHITE

        self:DrawGlyph2D(entry[1], cursor + icon, y, icon, color)
        draw.SimpleText(labels[i], font, cursor + icon * 2.6, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        cursor = cursor + widths[i] + gap
    end

    return y + icon
end

--- Paints what the puzzle asks of the player, the controls, the legend of what the pieces are and, while hacking, the time left and the alarm.
---@realm client
function marauth.puzzle:HUDPaint()
    local active = self.active
    if ( !active ) then return end

    local width, height = ScrW(), ScrH()
    local x = width * 0.5
    local y = height * 0.8
    local definition = active.definition

    draw.SimpleText(marauth.typography.Upper(marauth.language:Translate(definition.hint or definition.name or "")), "marauth.puzzle.hint", x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    draw.SimpleText(marauth.language:Translate(definition.controls or "@puzzle.hud.controls"), "marauth.puzzle.status", x, y + ScreenScaleH(12), MARAUTH_COLOR_GRAY_LIGHT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local legendBottom = self:DrawLegend(definition.legend, x, y + ScreenScaleH(24))

    if ( active.mode != MARAUTH_PUZZLE_MODE_HACK ) then return end

    local remaining = math.max(0, ( active.deadline or CurTime() ) - CurTime())
    local barWidth = ScreenScaleH(120)
    local barHeight = math.max(2, ScreenScaleH(2))
    local barY = legendBottom + ScreenScaleH(10)

    draw.SimpleText(string.format("%d:%02d", math.floor(remaining / 60), math.floor(remaining % 60)), "marauth.puzzle.status", x - barWidth * 0.5, barY - ScreenScaleH(5), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(marauth.language:Get("puzzle.hud.alarm"), "marauth.puzzle.status", x + barWidth * 0.5, barY - ScreenScaleH(5), MARAUTH_COLOR_ERROR, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    surface.SetDrawColor(255, 255, 255, 30)
    surface.DrawRect(x - barWidth * 0.5, barY, barWidth, barHeight)
    surface.SetDrawColor(MARAUTH_COLOR_ERROR)
    surface.DrawRect(x - barWidth * 0.5, barY, barWidth * math.Clamp(active.alarm, 0, 1), barHeight)
end

hook.Add("InputMouseApply", "marauth.puzzle.mouse", function(command, dx, dy, angles)
    return marauth.puzzle:InputMouseApply(command, dx, dy, angles)
end)

hook.Add("CreateMove", "marauth.puzzle.keys", function(command)
    marauth.puzzle:CreateMove(command)
end)

hook.Add("PlayerBindPress", "marauth.puzzle.wheel", function(_, bind, bPressed)
    return marauth.puzzle:PlayerBindPress(bind, bPressed)
end)

hook.Add("Think", "marauth.puzzle.think", function()
    marauth.puzzle:Think()
end)

hook.Remove("PostDrawTranslucentRenderables", "marauth.puzzle.surface")

hook.Add("PreDrawHUD", "marauth.puzzle.draw", function()
    marauth.puzzle:DrawSurface()
    marauth.puzzle:Draw()
end)

hook.Add("HUDPaint", "marauth.puzzle.hud", function()
    marauth.puzzle:HUDPaint()
end)
