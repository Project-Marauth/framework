--- Server half of the puzzle service: opens a session on a device, checks every move the client sends against the state only the server holds, keeps a stepped-away session's progress for a while, fills and drains each device's alarm, and hands the outcome to the device and the `OnPuzzleSolved` / `OnPuzzleFailed` hooks.
---@realm server
marauth.puzzle = marauth.puzzle or {}
marauth.puzzle.sessions = marauth.puzzle.sessions or {}
marauth.puzzle.paused = marauth.puzzle.paused or {}
marauth.puzzle.lockouts = marauth.puzzle.lockouts or {}
marauth.puzzle.alarms = marauth.puzzle.alarms or setmetatable({}, { __mode = "k" })

-- Moves one message may carry, and the shortest gap between two messages of one session.
local MAX_MOVES = 16
local MESSAGE_GAP = 0.04

-- Seconds after a puzzle opens during which the Use press that opened it cannot close it again.
local OPEN_GRACE = 0.4

-- The panel a surface type is drawn on when a staff test opens it with no device: how far in front of the eyes, and its size in units.
local TEST_SURFACE_DISTANCE = 28
local TEST_SURFACE_WIDTH = 24
local TEST_SURFACE_HEIGHT = 16

--- Returns the puzzle a device offers this player, `{ type, tier, mode, tools, reach }`, or nil. `reach` replaces `MARAUTH_PUZZLE_REACH` for a device out of arm's reach. The device's own `GetPuzzle(client)` answers first; a `GetEntityPuzzle(entity, client, puzzle)` listener may then replace the answer, so a schema can put puzzles on entities it did not write.
---@realm server
---@param entity Entity The device.
---@param client Player The player who would play it.
---@return table|nil puzzle
function marauth.puzzle:GetEntityPuzzle(entity, client)
    if ( !IsValid(entity) ) then return nil end

    local puzzle = isfunction(entity.GetPuzzle) and entity:GetPuzzle(client) or nil
    local replaced = hook.Run("GetEntityPuzzle", entity, client, puzzle)
    if ( replaced != nil ) then
        puzzle = replaced or nil
    end

    return istable(puzzle) and puzzle or nil
end

--- Returns how full a device's alarm is now, between 0 and 1, after its drain since it was last tripped.
---@realm server
---@param entity Entity The device.
---@return number level
function marauth.puzzle:GetAlarm(entity)
    local alarm = self.alarms[entity]
    if ( !alarm ) then return 0 end

    return math.max(0, alarm.value - ( CurTime() - alarm.time ) * MARAUTH_PUZZLE_ALARM_DECAY)
end

--- Fills a device's alarm by a share of a full one and returns the new level.
---@realm server
---@param entity Entity The device.
---@param amount number Share of a full alarm.
---@return number level
function marauth.puzzle:AddAlarm(entity, amount)
    if ( !IsValid(entity) ) then return 0 end

    local level = math.Clamp(self:GetAlarm(entity) + amount, 0, 1)
    self.alarms[entity] = { value = level, time = CurTime() }

    return level
end

--- Empties a device's alarm, as a repair does.
---@realm server
---@param entity Entity The device.
function marauth.puzzle:ResetAlarm(entity)
    self.alarms[entity] = nil
end

--- Returns whether a player is still kept off a device after setting its alarm off.
---@realm server
---@param client Player
---@param entity Entity
---@return boolean bLockedOut
function marauth.puzzle:IsLockedOut(client, entity)
    local lockouts = self.lockouts[client]
    local deadline = lockouts and lockouts[entity]

    return deadline != nil and deadline > CurTime()
end

--- Returns the open session a player is playing, if any.
---@realm server
---@param client Player
---@return table|nil session
function marauth.puzzle:GetSession(client)
    return self.sessions[client]
end

--- Returns the open session played on a device, if any.
---@realm server
---@param entity Entity
---@return table|nil session
function marauth.puzzle:GetEntitySession(entity)
    for _, session in pairs(self.sessions) do
        if ( session.entity == entity ) then
            return session
        end
    end

    return nil
end

--- Returns where the player is measured from for the reach rule: the nearest point of the device, or the spot a device-less test session opened at.
---@realm server
---@param session table
---@return Vector position
local function getSessionAnchor(session)
    local client = session.client
    if ( session.bHasEntity and IsValid(session.entity) ) then
        return session.entity:NearestPoint(client:EyePos())
    end

    return session.anchor
end

--- Returns the reason a player may not open a puzzle on a device, or nil when they may.
---@realm server
---@param client Player
---@param entity Entity|nil The device, or nil for a staff test.
---@param puzzle table The puzzle the device offers.
---@return string|nil reason
---@return string|nil message A listener's own refusal text.
function marauth.puzzle:CheckStart(client, entity, puzzle)
    if ( !client:Alive() or !client:GetCharacter() ) then return MARAUTH_PUZZLE_REASON_REFUSED end
    if ( !istable(puzzle) or !self:GetType(puzzle.type) ) then return MARAUTH_PUZZLE_REASON_NO_PUZZLE end
    if ( puzzle.mode != MARAUTH_PUZZLE_MODE_FIX and puzzle.mode != MARAUTH_PUZZLE_MODE_HACK ) then return MARAUTH_PUZZLE_REASON_NO_PUZZLE end

    if ( IsValid(entity) ) then
        if ( client:EyePos():Distance(entity:NearestPoint(client:EyePos())) > ( tonumber(puzzle.reach) or MARAUTH_PUZZLE_REACH ) ) then return MARAUTH_PUZZLE_REASON_TOO_FAR end
        if ( self:IsLockedOut(client, entity) ) then return MARAUTH_PUZZLE_REASON_LOCKED_OUT end

        local other = self:GetEntitySession(entity)
        if ( other and other.client != client ) then return MARAUTH_PUZZLE_REASON_BUSY end
    end

    if ( istable(puzzle.tools) ) then
        local weapon = client:GetActiveWeapon()
        if ( !IsValid(weapon) or !table.HasValue(puzzle.tools, weapon:GetClass()) ) then return MARAUTH_PUZZLE_REASON_REFUSED end
    end

    local answer = hook.Run("CanPlayerStartPuzzle", client, entity, puzzle)
    if ( answer == false ) then return MARAUTH_PUZZLE_REASON_REFUSED end
    if ( isstring(answer) ) then return MARAUTH_PUZZLE_REASON_REFUSED, answer end

    return nil
end

--- Tells a player why a puzzle did not open.
---@realm server
---@param client Player
---@param reason string A MARAUTH_PUZZLE_REASON_* code.
---@param message? string Text to show instead of the code's own.
function marauth.puzzle:Refuse(client, reason, message)
    client:Notify(message or self:GetReasonMessage(reason))
end

--- Takes a stepped-away session back up when it was on the same device and its progress is still kept.
---@realm server
---@param client Player
---@param entity Entity|nil
---@param typeID string
---@return table|nil session
function marauth.puzzle:TakePaused(client, entity, typeID)
    local paused = self.paused[client]
    if ( !paused ) then return nil end

    self.paused[client] = nil

    if ( paused.keepUntil < CurTime() or paused.typeID != typeID ) then return nil end
    if ( paused.bHasEntity and paused.entity != entity ) then return nil end
    if ( !paused.bHasEntity and IsValid(entity) ) then return nil end

    return paused
end

--- Opens the puzzle a device offers for a player, or tells them why it does not open. `override` stands in for the device's own puzzle; staff tests pass it with no device at all.
---@realm server
---@param client Player The player.
---@param entity Entity|nil The device.
---@param override? table A puzzle `{ type, tier, mode }` to play instead of the device's.
---@return boolean bOpened
function marauth.puzzle:Start(client, entity, override)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    local bHasEntity = IsValid(entity)
    local puzzle = override or ( bHasEntity and self:GetEntityPuzzle(entity, client) ) or nil
    if ( !puzzle ) then
        self:Refuse(client, MARAUTH_PUZZLE_REASON_NO_PUZZLE)
        return false
    end

    local current = self.sessions[client]
    if ( current ) then
        if ( current.entity == entity and current.bHasEntity == bHasEntity ) then return false end

        self:Pause(current, MARAUTH_PUZZLE_REASON_CANCELLED)
    end

    local reason, message = self:CheckStart(client, entity, puzzle)
    if ( reason ) then
        self:Refuse(client, reason, message)
        return false
    end

    local definition = self:GetType(puzzle.type)
    local session = self:TakePaused(client, bHasEntity and entity or nil, definition.id)
    if ( session and isfunction(definition.OnResume) ) then
        definition:OnResume(session.state, CurTime() - session.startedAt)
    end

    if ( !session ) then
        local tier = self:ClampTier(puzzle.tier)
        local skill = hook.Run("GetPuzzleSkill", client, definition.id, puzzle.mode) or 0
        local knobs = self:ResolveKnobs(definition, tier, skill)
        local seed = math.random(1, 2147483645)

        session = {
            typeID = definition.id,
            tier = tier,
            mode = puzzle.mode,
            knobs = knobs,
            seed = seed,
            state = definition:Generate(self:NewRandom(seed), knobs),
            startedAt = CurTime(),
            mistakes = 0,
        }

        if ( !istable(session.state) ) then
            marauth.util:PrintWarning("Puzzle type \"" .. definition.id .. "\" generated no layout for seed " .. seed .. ".")
            self:Refuse(client, MARAUTH_PUZZLE_REASON_NO_PUZZLE)
            return false
        end

        if ( puzzle.mode == MARAUTH_PUZZLE_MODE_HACK ) then
            session.deadline = CurTime() + ( tonumber(knobs.hackTime) or MARAUTH_PUZZLE_HACK_TIME[tier] )
        end
    end

    local weapon = client:GetActiveWeapon()

    session.client = client
    session.entity = bHasEntity and entity or nil
    session.bHasEntity = bHasEntity
    session.anchor = client:EyePos()
    session.weapon = IsValid(weapon) and weapon or nil
    session.reach = tonumber(puzzle.reach)
    session.token = util.CRC(client:SteamID64() .. SysTime() .. math.random())
    session.openedAt = CurTime()
    session.lastMessageAt = 0

    self.sessions[client] = session
    client:SetLocalSyncVar("puzzle.active", true)

    local payload = {
        token = session.token,
        type = session.typeID,
        tier = session.tier,
        mode = session.mode,
        view = definition:GetView(session.state),
        entity = session.entity,
        startedAt = session.startedAt,
        deadline = session.deadline,
        alarm = bHasEntity and self:GetAlarm(entity) or 0,
        mistakes = session.mistakes,
        surface = self:GetSurface(client, bHasEntity and entity or nil, definition),
    }

    net.Start("marauth.puzzle.open")
        net.WriteTable(payload)
    net.Send(client)

    hook.Run("OnPuzzleStarted", client, session.entity, session)

    return true
end

--- Returns the surface a type that is not played on the sphere is drawn on: the device's own `GetPuzzleSurface()`, or, with no device behind the session (a staff test), an upright panel at arm's length in front of the player.
---@realm server
---@param client Player
---@param entity? Entity
---@param definition table
---@return table|nil surface `{ origin, right, up, normal, width, height }`, or nil for a sphere type.
function marauth.puzzle:GetSurface(client, entity, definition)
    if ( definition.bSphere ) then return nil end

    if ( IsValid(entity) ) then
        return isfunction(entity.GetPuzzleSurface) and entity:GetPuzzleSurface() or nil
    end

    local forward = client:GetAimVector()
    forward.z = 0
    forward:Normalize()

    local right = forward:Cross(Vector(0, 0, 1))

    return {
        origin = client:EyePos() + forward * TEST_SURFACE_DISTANCE,
        right = right,
        up = Vector(0, 0, 1),
        normal = -forward,
        width = TEST_SURFACE_WIDTH,
        height = TEST_SURFACE_HEIGHT,
    }
end

--- Plays the moves a client sent on its open session and sends back what changed, with the mistakes counted so far so the client can sound each one. Moves for a session that is not open, or sent faster than a person plays, are dropped.
---@realm server
---@param client Player
---@param token string The session token the client was given.
---@param moves table A list of moves in the type's own shape.
---@param input? string "press" or "input" when the player worked the tool's buttons with this batch.
function marauth.puzzle:Move(client, token, moves, input)
    local session = self.sessions[client]
    if ( !session or session.token != token ) then return end
    if ( CurTime() - session.lastMessageAt < MESSAGE_GAP ) then return end

    session.lastMessageAt = CurTime()

    if ( input ) then
        self:PlayInput(session, input)
    end

    local definition = self:GetType(session.typeID)
    local updates = {}
    local elapsed = CurTime() - session.startedAt
    local mistakesBefore = session.mistakes

    for i = 1, math.min(#moves, MAX_MOVES) do
        local move = moves[i]
        if ( !istable(move) ) then break end

        local status, update = definition:ApplyMove(session.state, move, elapsed)
        if ( !status ) then break end

        if ( update ) then
            updates[#updates + 1] = update
        end

        if ( status == MARAUTH_PUZZLE_MOVE_SOLVED ) then
            self:SendUpdate(session, updates)
            self:Finish(session, MARAUTH_PUZZLE_REASON_SOLVED)
            return
        end

        if ( status == MARAUTH_PUZZLE_MOVE_MISTAKE and self:Mistake(session) ) then return end
    end

    if ( #updates == 0 and session.mistakes == mistakesBefore ) then return end

    self:SendUpdate(session, updates)
end

--- Sends a session's player what a batch of moves changed, with the alarm and the mistakes counted so far. Sent before the close of a solved session too, so the client shows the finished puzzle.
---@realm server
---@param session table
---@param updates table The type's updates, in order.
function marauth.puzzle:SendUpdate(session, updates)
    local payload = {
        token = session.token,
        updates = updates,
        alarm = session.bHasEntity and self:GetAlarm(session.entity) or 0,
        mistakes = session.mistakes,
    }

    net.Start("marauth.puzzle.update")
        net.WriteTable(payload)
    net.Send(session.client)
end

--- Lets the tool in hand play its buttons for the player's work: `weapon:OnPuzzleInput(kind)` when it has one, then the `OnPuzzleInput(client, kind)` hook.
---@realm server
---@param session table
---@param kind string "press" for a deliberate action, "input" for steady work.
function marauth.puzzle:PlayInput(session, kind)
    local weapon = session.weapon
    if ( IsValid(weapon) and isfunction(weapon.OnPuzzleInput) ) then
        weapon:OnPuzzleInput(kind)
    end

    hook.Run("OnPuzzleInput", session.client, kind)
end

--- Counts a mistake on a session. While hacking it fills the device's alarm, and a full alarm ends the session. Returns whether the session ended.
---@realm server
---@param session table
---@return boolean bEnded
function marauth.puzzle:Mistake(session)
    session.mistakes = session.mistakes + 1

    if ( session.mode != MARAUTH_PUZZLE_MODE_HACK or !session.bHasEntity ) then return false end

    local step = tonumber(session.knobs.alarmStep) or MARAUTH_PUZZLE_ALARM_STEP[session.tier]
    if ( self:AddAlarm(session.entity, step) < 1 ) then return false end

    self:Finish(session, MARAUTH_PUZZLE_REASON_ALARM)

    return true
end

--- Builds the summary of a session that outcome hooks receive.
---@realm server
---@param session table
---@return table info `{ type, tier, mode, mistakes, duration }`
local function describe(session)
    return {
        type = session.typeID,
        tier = session.tier,
        mode = session.mode,
        mistakes = session.mistakes,
        duration = CurTime() - session.startedAt,
    }
end

--- Closes a session for good with an outcome: solved, alarm or timeout. A solve goes to the device's `OnPuzzleSolved(client, info)` and the `OnPuzzleSolved` hook; anything else to `OnPuzzleFailed(client, info, reason)` and its hook, and a full alarm also keeps the player off the device and runs `OnPuzzleAlarm`.
---@realm server
---@param session table
---@param reason string A MARAUTH_PUZZLE_REASON_* code.
function marauth.puzzle:Finish(session, reason)
    local client = session.client
    self:Release(session, reason)

    local entity = session.entity
    local info = describe(session)

    if ( reason == MARAUTH_PUZZLE_REASON_SOLVED ) then
        if ( IsValid(entity) and isfunction(entity.OnPuzzleSolved) ) then
            entity:OnPuzzleSolved(client, info)
        end

        hook.Run("OnPuzzleSolved", client, entity, info)
        return
    end

    if ( reason == MARAUTH_PUZZLE_REASON_ALARM and IsValid(entity) ) then
        self.lockouts[client] = self.lockouts[client] or setmetatable({}, { __mode = "k" })
        self.lockouts[client][entity] = CurTime() + MARAUTH_PUZZLE_LOCKOUT
    end

    if ( IsValid(entity) and isfunction(entity.OnPuzzleFailed) ) then
        entity:OnPuzzleFailed(client, info, reason)
    end

    hook.Run("OnPuzzleFailed", client, entity, info, reason)

    if ( reason == MARAUTH_PUZZLE_REASON_ALARM ) then
        hook.Run("OnPuzzleAlarm", client, entity, info)
    end
end

--- Closes a session without an outcome and keeps its progress, so opening the same device again soon carries on from where it stopped.
---@realm server
---@param session table
---@param reason string A MARAUTH_PUZZLE_REASON_* code, usually paused or cancelled.
function marauth.puzzle:Pause(session, reason)
    self:Release(session, reason)

    session.keepUntil = CurTime() + MARAUTH_PUZZLE_KEEP_PROGRESS
    self.paused[session.client] = session
end

--- Takes a session off its player and tells their client it closed.
---@realm server
---@param session table
---@param reason string A MARAUTH_PUZZLE_REASON_* code.
function marauth.puzzle:Release(session, reason)
    local client = session.client
    if ( self.sessions[client] == session ) then
        self.sessions[client] = nil
    end

    if ( !IsValid(client) ) then return end

    client:SetLocalSyncVar("puzzle.active", nil)

    local payload = { token = session.token, reason = reason }

    net.Start("marauth.puzzle.close")
        net.WriteTable(payload)
    net.Send(client)
end

--- Closes a player's open session, keeping its progress. Called when they jump, are hurt, die, holster or press Use again.
---@realm server
---@param client Player
---@param reason? string A MARAUTH_PUZZLE_REASON_* code; defaults to paused.
function marauth.puzzle:Interrupt(client, reason)
    local session = self.sessions[client]
    if ( !session ) then return end

    self:Pause(session, reason or MARAUTH_PUZZLE_REASON_PAUSED)
end

--- Closes a player's open session from their own Use press, unless it is the press that opened it.
---@realm server
---@param client Player
function marauth.puzzle:OnUsePressed(client)
    local session = self.sessions[client]
    if ( !session or CurTime() - session.openedAt < OPEN_GRACE ) then return end

    self:Pause(session, MARAUTH_PUZZLE_REASON_CANCELLED)
end

--- Checks every open session: the player is still there, alive, close enough and holding the tool they opened it with, and a hack has time left.
---@realm server
function marauth.puzzle:Sweep()
    for client, session in pairs(self.sessions) do
        if ( !IsValid(client) ) then
            self.sessions[client] = nil
        elseif ( !client:Alive() ) then
            self:Pause(session, MARAUTH_PUZZLE_REASON_PAUSED)
        elseif ( session.bHasEntity and !IsValid(session.entity) ) then
            self:Release(session, MARAUTH_PUZZLE_REASON_CANCELLED)
        elseif ( session.deadline and session.deadline <= CurTime() ) then
            if ( session.bHasEntity ) then
                self:AddAlarm(session.entity, tonumber(session.knobs.alarmStep) or MARAUTH_PUZZLE_ALARM_STEP[session.tier])
            end

            self:Finish(session, MARAUTH_PUZZLE_REASON_TIMEOUT)
        elseif ( client:EyePos():Distance(getSessionAnchor(session)) > ( session.reach or MARAUTH_PUZZLE_REACH ) ) then
            self:Pause(session, MARAUTH_PUZZLE_REASON_TOO_FAR)
        elseif ( session.weapon and client:GetActiveWeapon() != session.weapon ) then
            self:Pause(session, MARAUTH_PUZZLE_REASON_PAUSED)
        end
    end
end

--- Solves the puzzle on a device without playing it, as a staff override. An open session on the device is solved for its player; otherwise the device's outcome runs for the staff member in the mode the device offers them.
---@realm server
---@param caller Player The staff member.
---@param entity Entity The device.
---@return boolean bSolved
function marauth.puzzle:ForceSolve(caller, entity)
    if ( !IsValid(entity) ) then return false end

    local session = self:GetEntitySession(entity)
    if ( session ) then
        self:Finish(session, MARAUTH_PUZZLE_REASON_SOLVED)
        return true
    end

    local puzzle = self:GetEntityPuzzle(entity, caller)
    if ( !puzzle ) then return false end

    local info = {
        type = puzzle.type,
        tier = self:ClampTier(puzzle.tier),
        mode = puzzle.mode,
        mistakes = 0,
        duration = 0,
        bForced = true,
    }

    if ( isfunction(entity.OnPuzzleSolved) ) then
        entity:OnPuzzleSolved(caller, info)
    end

    hook.Run("OnPuzzleSolved", caller, entity, info)

    return true
end

--- Forgets everything held for a player who left.
---@realm server
---@param client Player
function marauth.puzzle:Forget(client)
    self.sessions[client] = nil
    self.paused[client] = nil
    self.lockouts[client] = nil
end
