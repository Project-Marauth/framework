marauth.addon:Require("motion")

local motion = marauth.view.motion

local leftTrace = { mask = MASK_SOLID, output = {} }
local rightTrace = { mask = MASK_SOLID, output = {} }
local frontTrace = { mask = MASK_SOLID, output = {} }

marauth.view.clearance = {
    left = 0,
    right = 0,
    front = 0,
    force = 0,
    value = 0,
    velocity = 0,
    depress = 0,
}

--- The sign of a number, with zero as its own case, so a reading sitting exactly at rest is not read as belonging to either side.
local function Sign(value)
    return ( value > 0 and 1 ) or ( value < 0 and -1 ) or 0
end

--- True when the reading is growing in the direction it was already going, which is a wall closing in rather than one falling away. A flip counts as falling away because the weapon has to come back through the middle before it can go the other way.
local function IsClosing(target, current)
    if ( math.abs(target) <= math.abs(current) ) then return false end

    local currentSign = Sign(current)

    return currentSign == 0 or Sign(target) == currentSign
end

--- Returns how close a forward trace from `start` came to something, 0 for nothing within reach and 1 for a surface flush against the probe.
local function Probe(trace, start, direction, reach, filter)
    trace.start = start
    trace.endpos = start + direction * reach
    trace.filter = filter

    util.TraceLine(trace)

    local result = trace.output

    return result.Hit and ( 1 - result.Fraction ) or 0
end

--- Casts the three probes and advances the tuck. Nothing is drawn or applied here; the layer is a reading and a spring, and `weapon.lua` decides what to do with it.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceClearance(client, delta)
    local clearance = self.clearance

    if ( !marauth.option:Get("view.clearance", true) or self.body.bNoclip ) then
        clearance.left = 0
        clearance.right = 0
        clearance.front = 0
        clearance.force = motion.Approach(clearance.force, 0, MARAUTH_CONFIG_VIEW_CLEARANCE_OUT_RATE, delta)
        clearance.depress = motion.Approach(clearance.depress, 0, MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_RATE, delta)
        clearance.value, clearance.velocity = motion.Spring(clearance.value, clearance.velocity, 0, MARAUTH_CONFIG_VIEW_CLEARANCE_STIFFNESS, MARAUTH_CONFIG_VIEW_CLEARANCE_DAMPING, delta)

        return
    end

    local eyePos = client:EyePos()
    local angles = client:EyeAngles()
    local forward = angles:Forward()
    local offset = angles:Right() * MARAUTH_CONFIG_VIEW_CLEARANCE_WIDTH

    clearance.left = Probe(leftTrace, eyePos - offset, forward, MARAUTH_CONFIG_VIEW_CLEARANCE_REACH, client)
    clearance.right = Probe(rightTrace, eyePos + offset, forward, MARAUTH_CONFIG_VIEW_CLEARANCE_REACH, client)
    clearance.front = Probe(frontTrace, eyePos, forward, MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_REACH, client)

    local target = clearance.left - clearance.right
    local rate = IsClosing(target, clearance.force) and MARAUTH_CONFIG_VIEW_CLEARANCE_IN_RATE or MARAUTH_CONFIG_VIEW_CLEARANCE_OUT_RATE

    clearance.force = motion.Approach(clearance.force, target, rate, delta)
    clearance.depress = motion.Approach(clearance.depress, clearance.front, IsClosing(clearance.front, clearance.depress) and MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_RATE or MARAUTH_CONFIG_VIEW_CLEARANCE_OUT_RATE, delta)
    clearance.value, clearance.velocity = motion.Spring(clearance.value, clearance.velocity, clearance.force, MARAUTH_CONFIG_VIEW_CLEARANCE_STIFFNESS, MARAUTH_CONFIG_VIEW_CLEARANCE_DAMPING, delta)
end

--- Lays the tuck over the viewmodel: a cant away from the near wall, a shift and a drop that differ left from right, and the depression of a barrel that has run out of room in front of it. Left and right are not mirror images because a weapon is not carried on the centreline. A right-handed rifle already sits to the right of the sightline, so there is more room to pull it further left than there is to push it right, and mirroring the two is what makes corner clearance read as a screen effect instead of as a person moving a rifle. Each side is measured **from zero** rather than interpolated between the two extremes. Blending across a single 0-1 axis is the obvious way to write it and is wrong in a way that is easy to miss: with the two sides set to different amounts, the midpoint of that blend is not zero, so a weapon standing in an open field with nothing near it sits permanently offset by half the difference. The bug is invisible in a corridor and constant everywhere else.
---@realm client
function marauth.view:ApplyClearance()
    local clearance = self.clearance
    local body = self.body
    local roll = Lerp(body.sights, MARAUTH_CONFIG_VIEW_CLEARANCE_ROLL, MARAUTH_CONFIG_VIEW_CLEARANCE_ROLL_ADS)
    local value = math.Clamp(clearance.value, -1, 1)
    local depress = clearance.depress
    local shift, drop

    if ( value < 0 ) then
        shift = value * MARAUTH_CONFIG_VIEW_CLEARANCE_SHIFT_LEFT
        drop = -value * MARAUTH_CONFIG_VIEW_CLEARANCE_DROP_LEFT
    else
        shift = value * MARAUTH_CONFIG_VIEW_CLEARANCE_SHIFT_RIGHT
        drop = value * MARAUTH_CONFIG_VIEW_CLEARANCE_DROP_RIGHT
    end

    self:AddWeapon(
        -depress * MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_BACK,
        shift,
        -drop - depress * MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_DROP,
        depress * MARAUTH_CONFIG_VIEW_CLEARANCE_FRONT_PITCH,
        0,
        value * roll
    )
end

--- Returns the clearance layer's state as one readable line, for the console report.
---@realm client
---@return string clearance
function marauth.view:DescribeClearance()
    local clearance = self.clearance

    if ( !marauth.option:Get("view.clearance", true) ) then return "off by preference" end

    return string.format("probes L %.2f  R %.2f  F %.2f  force %+.2f  tuck %+.2f  depress %.2f", clearance.left, clearance.right, clearance.front, clearance.force, clearance.value, clearance.depress)
end
