marauth.addon:Require("motion")

local motion = marauth.view.motion

marauth.view.inertia = {
    smoothedX = 0,
    smoothedY = 0,
    lean = 0,
    leanRight = 0,
    turn = 0,
    strafe = 0,
    roll = 0,
    cant = 0,
    lagPitch = 0,
    yawRate = 0,
    commandYaw = 0,
    commandTime = 0,
}

local COMMAND_STALE_TICKS = 3

--- Source's `CalcRoll`, transcribed from `baseplayer_shared.cpp`: the lateral component of the velocity, ramped linearly to the full angle at the reference speed and flat past it. Kept in its original form rather than rewritten as a clamp, because the flat top past the reference speed is the whole character of it: a body sliding sideways at twice the reference does not lean twice as far.
local function CalcRoll(right, velocity, rollAngle, rollSpeed)
    local side = velocity:Dot(right)
    local sign = side < 0 and -1 or 1

    side = math.abs(side)

    if ( side < rollSpeed ) then
        return side * rollAngle / rollSpeed * sign
    end

    return rollAngle * sign
end

--- Samples turn intent from movement commands so mouse rotation remains independent of locomotion acceleration.
---@realm client
---@param cmd CUserCmd The command being built.
function marauth.view:SampleCommand(cmd)
    local inertia = self.inertia
    local yaw = cmd:GetViewAngles().y

    inertia.yawRate = math.AngleDifference(yaw, inertia.commandYaw) / math.max(engine.TickInterval(), 0.001)
    inertia.commandYaw = yaw
    inertia.commandTime = CurTime()
end

--- True when a movement command has arrived recently enough for its readings to mean anything.
---@realm client
---@return boolean bFresh
function marauth.view:HasFreshCommand()
    return CurTime() - self.inertia.commandTime <= math.max(engine.TickInterval(), 0.001) * COMMAND_STALE_TICKS
end

--- Returns how much of a roll survives the player being down their sights. One number, applied to every roll term, so the whole family comes down together.
---@realm client
---@return number scale
function marauth.view:GetRollScale()
    return Lerp(self.body.sights, MARAUTH_CONFIG_VIEW_ROLL_HIP, MARAUTH_CONFIG_VIEW_ROLL_ADS)
end

--- Advances the lean, the turn, the brace, the lateral roll, the sight cant and the pitch lag. The acceleration is taken as the gap between the velocity and a smoothed copy of itself rather than as a frame difference divided by frame time: a networked velocity only moves on a tick, so at two hundred frames against sixty-six ticks two frames in three would see no change at all and the third would see a spike.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceInertia(client, delta)
    local body = self.body
    local inertia = self.inertia
    local velocity = body.velocity
    local fraction = 1 - math.exp(-MARAUTH_CONFIG_VIEW_ACCEL_RATE * delta)

    inertia.smoothedX = Lerp(fraction, inertia.smoothedX, velocity.x)
    inertia.smoothedY = Lerp(fraction, inertia.smoothedY, velocity.y)

    local differenceX = velocity.x - inertia.smoothedX
    local differenceY = velocity.y - inertia.smoothedY
    local yaw = math.rad(body.yaw)
    local cosYaw, sinYaw = math.cos(yaw), math.sin(yaw)
    local localForward = differenceX * cosYaw + differenceY * sinYaw
    local localRight = differenceX * sinYaw - differenceY * cosYaw

    inertia.lean = motion.Approach(inertia.lean, math.Clamp(-localForward / MARAUTH_CONFIG_VIEW_ACCEL_REFERENCE, -1, 1), MARAUTH_CONFIG_VIEW_LEAN_RATE, delta)
    inertia.leanRight = motion.Approach(inertia.leanRight, math.Clamp(-localRight / MARAUTH_CONFIG_VIEW_ACCEL_REFERENCE, -1, 1), MARAUTH_CONFIG_VIEW_LEAN_RATE, delta)
    local bFresh = self:HasFreshCommand()

    inertia.turn = motion.Approach(inertia.turn, bFresh and math.Clamp(inertia.yawRate / MARAUTH_CONFIG_VIEW_TURN_FULL, -1, 1) or 0, MARAUTH_CONFIG_VIEW_TURN_RATE, delta)
    local sideSpeed = velocity.x * sinYaw - velocity.y * cosYaw
    local strafe = math.Clamp(sideSpeed / math.max(client:GetWalkSpeed(), 1), -1, 1) * body.gaitWeight
    inertia.strafe = motion.Approach(inertia.strafe, strafe, MARAUTH_CONFIG_VIEW_STRAFE_RATE, delta)

    local right = Angle(0, body.yaw, 0):Right()
    local target = body.bNoclip and 0 or CalcRoll(right, velocity, MARAUTH_CONFIG_VIEW_ROLL_ANGLE, MARAUTH_CONFIG_VIEW_ROLL_SPEED)

    inertia.roll = motion.Approach(inertia.roll, target, MARAUTH_CONFIG_VIEW_ROLL_RATE, delta)
    inertia.cant = motion.Approach(inertia.cant, body.sights * MARAUTH_CONFIG_VIEW_ADS_CANT * MARAUTH_CONFIG_VIEW_ADS_CANT_SIDE, MARAUTH_CONFIG_VIEW_ADS_CANT_RATE, delta)
    inertia.lagPitch = motion.Approach(inertia.lagPitch, body.pitch, MARAUTH_CONFIG_VIEW_PITCH_LAG_RATE, delta)
end

--- Lays the lean, the turn, the brace, the roll and the cant over the frame.
---@realm client
function marauth.view:ApplyInertia()
    local inertia = self.inertia
    local rollScale = self:GetRollScale()

    self:Add(
        inertia.lean * MARAUTH_CONFIG_VIEW_LEAN_FORWARD,
        inertia.leanRight * MARAUTH_CONFIG_VIEW_LEAN_RIGHT,
        0,
        inertia.lean * MARAUTH_CONFIG_VIEW_LEAN_PITCH,
        0,
        ( inertia.turn * MARAUTH_CONFIG_VIEW_TURN_ROLL * MARAUTH_CONFIG_VIEW_TURN_SIGN + inertia.strafe * MARAUTH_CONFIG_VIEW_STRAFE_ROLL + inertia.roll ) * rollScale + inertia.cant
    )
end

--- Lays the pitch lag over the frame: the gap between where the player is pointed and where the frame has caught up to, taken as an offset so a flick has weight behind it. Capped hard and chased fast, because this is the one layer in the addon that can be mistaken for input lag rather than felt as mass. Anything a player can still see a moment after they stopped moving the mouse has crossed that line.
---@realm client
function marauth.view:ApplyPitchLag()
    local inertia = self.inertia
    local offset = math.Clamp(( inertia.lagPitch - self.body.pitch ) * MARAUTH_CONFIG_VIEW_PITCH_LAG, -MARAUTH_CONFIG_VIEW_PITCH_LAG_MAX, MARAUTH_CONFIG_VIEW_PITCH_LAG_MAX)

    self:Add(0, 0, 0, offset, 0, 0)
end

--- Returns the inertia layer's state as one readable line, for the console report.
---@realm client
---@return string inertia
function marauth.view:DescribeInertia()
    local inertia = self.inertia

    return string.format("lean %+.2f/%+.2f  turn %+.2f  brace %+.2f  roll %+.2f  cant %+.2f  scale %.2f", inertia.lean, inertia.leanRight, inertia.turn, inertia.strafe, inertia.roll, inertia.cant, self:GetRollScale())
end
