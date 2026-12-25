marauth.addon:Require("motion")

local motion = marauth.view.motion

local CHANNELS = { "forward", "right", "up", "pitch", "yaw", "roll" }

local HARMONIC_SECOND = 0.14
local HARMONIC_SECOND_PHASE = 0.45 * math.pi
local HARMONIC_THIRD = 0.05
local HARMONIC_THIRD_PHASE = 1.15 * math.pi

local WAVE_NORMALISE = 1 / ( 1 + HARMONIC_SECOND + HARMONIC_THIRD )

local BOB_LATERAL_PHASE = 0.02

-- Footfalls the stride keeps waiting for the next reported step before it goes back to its own.
local SYNC_FOOTFALLS = 2.5

-- Share of the time between two footfalls that has to pass before another report counts as a new one.
local SYNC_REST = 0.4

-- How far the clock may be slowed and hurried to meet a reported step, as shares of its own pace.
local SYNC_SLOW = 0.6
local SYNC_HURRY = 1.5

local SEED_AMPLITUDE = 51199
local SEED_RATE = 60493

marauth.view.gait = marauth.view.gait or {
    clock = 0,
    elapsed = 0,
    live = table.Copy(MARAUTH_CONFIG_VIEW_GAIT_SLOW),
    target = table.Copy(MARAUTH_CONFIG_VIEW_GAIT_SLOW),
}

marauth.view.gait.correction = marauth.view.gait.correction or 0
marauth.view.gait.syncTime = marauth.view.gait.syncTime or 0

--- Returns the gait waveform at a point in the cycle: the fundamental with its two harmonics, normalised back to a peak of one.
local function Wave(phase)
    local theta = phase * 2 * math.pi

    return ( math.sin(theta) + HARMONIC_SECOND * math.sin(2 * theta + HARMONIC_SECOND_PHASE) + HARMONIC_THIRD * math.sin(3 * theta + HARMONIC_THIRD_PHASE) ) * WAVE_NORMALISE
end

--- Writes one profile over another.
local function CopyProfile(out, from)
    for i = 1, #CHANNELS do
        local key = CHANNELS[i]

        out[key] = from[key]
    end
end

--- Writes the blend of two profiles over a third.
local function LerpProfile(out, from, to, fraction)
    for i = 1, #CHANNELS do
        local key = CHANNELS[i]

        out[key] = Lerp(fraction, from[key], to[key])
    end
end

--- Returns how much of the stride the viewer has asked for. Its own preference rather than a share of the camera slider, because the stride is the one layer somebody is likely to want less of while keeping everything else: turning the master down to quieten a walk also takes the landing and the lean with it, and those are the parts that carry information.
---@realm client
---@return number strength How far the stride is taken, 0-2.
function marauth.view:GetStrideStrength()
    return math.Clamp(tonumber(marauth.option:Get("view.stride", 1)) or 1, 0, 2)
end

--- Returns the seconds between footfalls the stride should be running at, blended from a walk to a run by the gait fraction.
---@realm client
---@param client Player The viewer.
---@param body MarauthViewBody This frame's body.
---@return number interval
function marauth.view:GetStrideInterval(client, body)
    local style = self.style

    return Lerp(body.fraction, style.strideSlow or MARAUTH_CONFIG_VIEW_STRIDE_SLOW, style.strideFast or MARAUTH_CONFIG_VIEW_STRIDE_FAST)
end

--- Tells the stride that a foot has just met the ground. The frame drops onto that foot, and the clock is hurried or held back until its cycle agrees, so the camera walks on the steps that are heard. While steps keep being reported the clock adds none of its own. Reports that crowd each other, as when a gait restarts, count once.
---@realm client
---@param bSecondFoot boolean Whether it is the second foot of the gait cycle. The frame leans right onto the first foot and left onto the second.
function marauth.view:SyncStride(bSecondFoot)
    local gait = self.gait
    if ( CurTime() - gait.syncTime < self:GetStrideInterval(LocalPlayer(), self.body) * SYNC_REST ) then return end

    gait.correction = ( ( bSecondFoot and 0.5 or 0 ) - gait.clock + 0.5 ) % 1 - 0.5
    gait.syncTime = CurTime()

    self:Footfall(bSecondFoot)
end

--- Advances the stride clock and blends the live profile toward the one the body is asking for. The clock freezes rather than resetting when the player stops, so the walk resumes from where it stood instead of snapping to the top of a cycle, and the fade is carried by the body's gait weight instead.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceGait(delta)
    local client = LocalPlayer()
    local body = self.body
    local gait = self.gait
    local target = gait.target

    if ( body.bSwimming ) then
        CopyProfile(target, MARAUTH_CONFIG_VIEW_GAIT_SWIM)
    elseif ( body.bLadder ) then
        CopyProfile(target, MARAUTH_CONFIG_VIEW_GAIT_LADDER)
    elseif ( body.bCrouched ) then
        CopyProfile(target, MARAUTH_CONFIG_VIEW_GAIT_CROUCH)
    else
        LerpProfile(target, self.style.gaitSlow or MARAUTH_CONFIG_VIEW_GAIT_SLOW, self.style.gaitFast or MARAUTH_CONFIG_VIEW_GAIT_FAST, body.fraction)
    end

    local live = gait.live

    for i = 1, #CHANNELS do
        local key = CHANNELS[i]

        live[key] = motion.Approach(live[key], target[key], MARAUTH_CONFIG_VIEW_PROFILE_RATE, delta)
    end

    if ( !body.bMoving ) then return end

    local interval = self:GetStrideInterval(client, body)
    local bSynced = CurTime() - gait.syncTime < interval * SYNC_FOOTFALLS
    local drift = bSynced and 1 or 1 + self.Drift(gait.elapsed * MARAUTH_CONFIG_VIEW_RATE_DRIFT_RATE, SEED_RATE) * MARAUTH_CONFIG_VIEW_RATE_DRIFT
    local previous = gait.clock
    local advance = delta / ( 2 * interval ) * drift
    local correction = math.Clamp(gait.correction, -advance * SYNC_SLOW, advance * SYNC_HURRY)

    gait.elapsed = gait.elapsed + delta
    gait.correction = gait.correction - correction
    gait.clock = ( gait.clock + advance + correction ) % 1

    if ( !bSynced and math.floor(previous * 2) != math.floor(gait.clock * 2) ) then
        self:Footfall(gait.clock >= 0.5)
    end
end

--- Lays the stride over the frame. The vertical, the fore-and-aft and the pitch run at one footfall each; the lateral, the roll and the yaw run at one gait cycle, which is two footfalls. That two-to-one ratio, and the phase offset between the pair, is what traces a figure-of-eight rather than a line, and it is the whole difference between a walk and a machine.
---@realm client
function marauth.view:ApplyGait()
    local body = self.body
    local weight = body.gaitWeight
    if ( weight <= 0 ) then return end

    local gait = self.gait
    local profile = gait.live
    local cycle = gait.clock
    local bSecondFoot = cycle >= 0.5
    local stepPhase = ( cycle * 2 + ( bSecondFoot and MARAUTH_CONFIG_VIEW_ASYMMETRY_PHASE or 0 ) ) % 1
    local footGain = bSecondFoot and ( 1 - MARAUTH_CONFIG_VIEW_ASYMMETRY_GAIN ) or ( 1 + MARAUTH_CONFIG_VIEW_ASYMMETRY_GAIN )
    local amplitude = weight * self:GetStrideStrength() * Lerp(body.sights, 1, MARAUTH_CONFIG_VIEW_SIGHTS_SCALE) * ( 1 + self.Drift(gait.elapsed * MARAUTH_CONFIG_VIEW_AMPLITUDE_DRIFT_RATE, SEED_AMPLITUDE) * MARAUTH_CONFIG_VIEW_AMPLITUDE_DRIFT )
    local lateral = cycle - BOB_LATERAL_PHASE

    local stepWave = Wave(stepPhase) * footGain
    local stepQuad = Wave(stepPhase + 0.25) * footGain
    local cycleWave = Wave(lateral)
    local cycleQuad = Wave(lateral + 0.25)

    self:Add(
        stepQuad * profile.forward * amplitude,
        cycleWave * profile.right * amplitude,
        stepWave * profile.up * amplitude,
        stepWave * profile.pitch * amplitude,
        cycleQuad * profile.yaw * amplitude,
        cycleWave * profile.roll * amplitude
    )
end

--- Counter-rotates the frame against its own translation, which is what a vestibulo-ocular reflex does and what keeps a sprint legible rather than sickening. A camera that has slid sideways by a few hundredths of a unit has moved whatever it was looking at across the screen; turning back by the angle that subtends at the focus distance puts it back. Both compensations are positive. Getting either sign wrong does not merely fail to help; it doubles the parallax it was meant to cancel.
---@realm client
function marauth.view:ApplyGazeLock()
    local camera = self.camera

    self:Add(0, 0, 0,
        math.deg(math.atan(camera.up / MARAUTH_CONFIG_VIEW_GAZE_DISTANCE)) * MARAUTH_CONFIG_VIEW_GAZE_LOCK,
        math.deg(math.atan(camera.right / MARAUTH_CONFIG_VIEW_GAZE_DISTANCE)) * MARAUTH_CONFIG_VIEW_GAZE_LOCK,
        0)
end

--- Returns the stride's state as one readable line, for the console report.
---@realm client
---@return string stride
function marauth.view:DescribeGait()
    local gait = self.gait
    local body = self.body
    local interval = self:GetStrideInterval(LocalPlayer(), body)

    return string.format("cycle %.3f  interval %.3fs  rate %.2fHz  weight %.2f x%.2f", gait.clock, interval, 1 / ( 2 * interval ), body.gaitWeight, self:GetStrideStrength())
end
