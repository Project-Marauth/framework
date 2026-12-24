marauth.addon:Require("motion")

local motion = marauth.view.motion

local ATTACHMENT_NONE = 0

local MODE_CAMERA = "camera attachment"
local MODE_MUZZLE = "muzzle fallback"
local MODE_NONE = "nothing to read"

marauth.view.muzzle = {
    model = "",
    viewModel = nil,
    weapon = nil,
    sequence = -1,
    cycle = 0,
    sampleFrame = -1,
    attachment = ATTACHMENT_NONE,
    mode = MODE_NONE,
    reference = Angle(),
    referenceFrames = 0,
    bReferenced = false,
    raw = Angle(),
    last = Angle(),
    velocity = Angle(),
    offset = Angle(),
    applied = Angle(),
    appliedFrame = -1,
    weight = 0,
    frames = 0,
    rate = 0,
    rejected = 0,
}

--- Moves one angular component toward a target across the shortest arc, frame-rate independently. Lerping between two angles takes the long way round whenever they straddle the wrap, which for an attachment sitting near a half turn is most frames.
local function ApproachAngle(current, target, rate, delta)
    return math.NormalizeAngle(current + math.AngleDifference(target, current) * ( 1 - math.exp(-rate * delta) ))
end

--- Empties the tracker so the next frame is a fresh baseline rather than a difference against a pose that belonged to a different model.
local function ResetTracker(muzzle, model, attachment, mode)
    muzzle.viewModel = nil
    muzzle.weapon = nil
    muzzle.sequence = -1
    muzzle.cycle = 0
    muzzle.model = model
    muzzle.attachment = attachment
    muzzle.mode = mode
    muzzle.referenceFrames = 0
    muzzle.bReferenced = false
    muzzle.frames = 0
    muzzle.rate = 0

    muzzle.reference:Set(angle_zero)
    muzzle.raw:Set(angle_zero)
    muzzle.last:Set(angle_zero)
    muzzle.velocity:Set(angle_zero)
end

--- Returns the first attachment in a list the model actually has, and zero when it has none of them.
local function FindAttachment(vm, names)
    for i = 1, #names do
        local index = vm:LookupAttachment(names[i])

        if ( isnumber(index) and index > ATTACHMENT_NONE ) then return index end
    end

    return ATTACHMENT_NONE
end

--- Chooses which mechanism this viewmodel gets. A dedicated camera attachment always wins, because an authored camera move is the real thing and a differentiated barrel is a substitute for one.
---@realm client
---@param vm Entity The viewmodel.
---@return number attachment
---@return string mode
function marauth.view:FindMuzzleAttachment(vm)
    local index = FindAttachment(vm, MARAUTH_CONFIG_VIEW_MUZZLE_CAMERA_ATTACHMENTS)
    if ( index > ATTACHMENT_NONE ) then return index, MODE_CAMERA end

    index = FindAttachment(vm, MARAUTH_CONFIG_VIEW_MUZZLE_ATTACHMENTS)
    if ( index > ATTACHMENT_NONE ) then return index, MODE_MUZZLE end

    return ATTACHMENT_NONE, MODE_NONE
end

--- Returns how much of the weapon's camera animation the head takes, folding in the sight fraction and whether the base is already doing this job itself. Zero switches the layer off entirely, which is what a preference set to false, a weapon on the exclusion list and a SWEP declaring `ViewMuzzle = false` (one that plays its own camera animation) all come out as. `ViewMuzzle` may also be a method, asked every frame, for a weapon that animates the camera itself on some clips and not on others.
---@realm client
---@param client Player The viewer.
---@return number gain
function marauth.view:GetMuzzleGain(client)
    if ( !marauth.option:Get("view.muzzle", true) ) then return 0 end
    if ( !IsValid(client) ) then return 0 end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) or MARAUTH_CONFIG_VIEW_MUZZLE_EXCLUDE[weapon:GetClass()] ) then return 0 end

    local bMuzzle = weapon.ViewMuzzle
    if ( isfunction(bMuzzle) ) then bMuzzle = bMuzzle(weapon) end
    if ( bMuzzle == false ) then return 0 end

    local gain = Lerp(self.body.sights, MARAUTH_CONFIG_VIEW_MUZZLE_GAIN, MARAUTH_CONFIG_VIEW_MUZZLE_GAIN * MARAUTH_CONFIG_VIEW_MUZZLE_ADS)

    if ( self:IsCameraDriven() ) then
        gain = gain * MARAUTH_CONFIG_VIEW_MUZZLE_DRIVEN
    end

    return gain
end

--- Advances the gate: nothing while the weapon sits idle, everything while it is doing something, and falling away across the tail of a sequence so an animation that ends somewhere other than where it started does not park the camera there.
---@realm client
---@param vm Entity The viewmodel.
---@param delta number Seconds since the last advance.
---@return number weight
function marauth.view:AdvanceMuzzleGate(vm, delta)
    local muzzle = self.muzzle
    local target = 0

    if ( !self:IsIdleSequence(vm, vm:GetSequence()) ) then
        local tail = math.max(vm:GetCycle() - MARAUTH_CONFIG_VIEW_MUZZLE_TAIL, 0) / math.max(1 - MARAUTH_CONFIG_VIEW_MUZZLE_TAIL, 0.001)

        target = math.Clamp(1 - tail * tail, 0, 1)
    end

    muzzle.weight = motion.Approach(muzzle.weight, target, MARAUTH_CONFIG_VIEW_MUZZLE_GATE_RATE, delta)

    return muzzle.weight
end

--- Captures the attachment's rest pose, once, after the weapon has sat idle long enough for the reading to have settled. Nothing in the reference implementations does this, because they assume an animator authored the camera attachment at identity, and for a real camera attachment that is nearly always true. This layer reads whatever attachment it can find on whatever weapon it is handed, so the assumption is not available to it: one resting ten degrees off identity would otherwise lean the camera ten degrees for as long as the weapon is held. Subtracting a measured rest pose costs nothing when the assumption does hold, because the measurement is then zero.
---@realm client
---@param vm Entity The viewmodel.
function marauth.view:CaptureMuzzleReference(vm)
    local muzzle = self.muzzle
    if ( muzzle.bReferenced ) then return end

    if ( !self:IsIdleSequence(vm, vm:GetSequence()) ) then
        muzzle.referenceFrames = 0

        return
    end

    muzzle.referenceFrames = muzzle.referenceFrames + 1

    if ( muzzle.referenceFrames < MARAUTH_CONFIG_VIEW_MUZZLE_REFERENCE_FRAMES ) then return end

    muzzle.bReferenced = true
    muzzle.reference:Set(muzzle.raw)
end

--- Follows the authored camera motion. The reading is the offset: there is nothing to integrate and nothing to decay, because the animator already decided both.
local function AdvanceCameraMode(muzzle, delta)
    local reference = muzzle.reference
    local offset = muzzle.offset
    local rate = MARAUTH_CONFIG_VIEW_MUZZLE_SMOOTH

    offset.p = ApproachAngle(offset.p, math.AngleDifference(muzzle.raw.p, reference.p), rate, delta)
    offset.y = ApproachAngle(offset.y, math.AngleDifference(muzzle.raw.y, reference.y), rate, delta)
    offset.r = ApproachAngle(offset.r, math.AngleDifference(muzzle.raw.r, reference.r), rate, delta)
end

--- Manufactures camera motion from the barrel's travel, for weapons carrying none of their own. Velocity accumulates from the frame's travel, is pulled toward twice the negated offset so it self-centres, and is held inside a hard ceiling; the offset integrates it and decays proportionally toward nothing. The ceiling of thirty degrees a second is what lets an inspect or a reload carry the head by a few degrees; at the reference implementation's five it read as nothing at all.
local function AdvanceMuzzleMode(muzzle, delta)
    local velocity = muzzle.velocity
    local offset = muzzle.offset
    local gain = MARAUTH_CONFIG_VIEW_MUZZLE_PROCEDURAL_GAIN
    local cap = MARAUTH_CONFIG_VIEW_MUZZLE_VELOCITY_CAP
    local decay = MARAUTH_CONFIG_VIEW_MUZZLE_DECAY

    local travelP = math.AngleDifference(muzzle.raw.p, muzzle.last.p)
    local travelY = math.AngleDifference(muzzle.raw.y, muzzle.last.y)
    local travelR = math.AngleDifference(muzzle.raw.r, muzzle.last.r)

    velocity.p = math.Clamp(math.Approach(velocity.p + travelP * gain, -offset.p * 2, delta * decay), -cap, cap)
    velocity.y = math.Clamp(math.Approach(velocity.y + travelY * gain, -offset.y * 2, delta * decay), -cap, cap)
    velocity.r = math.Clamp(math.Approach(velocity.r + travelR * gain, -offset.r * 2, delta * decay), -cap, cap)

    offset.p = math.Clamp(offset.p + velocity.p * delta, -90, 90)
    offset.y = math.Clamp(offset.y + velocity.y * delta, -90, 90)
    offset.r = math.Clamp(offset.r + velocity.r * delta, -90, 90)

    offset.p = math.Approach(offset.p, 0, delta * math.abs(offset.p) * decay)
    offset.y = math.Approach(offset.y, 0, delta * math.abs(offset.y) * decay)
    offset.r = math.Approach(offset.r, 0, delta * math.abs(offset.r) * decay)
end

--- Lets the offset go without a reading to drive it, so switching the layer off or holstering a weapon returns the camera rather than stranding it wherever the last animation left it.
local function ReleaseOffset(muzzle, delta)
    local offset = muzzle.offset
    local rate = MARAUTH_CONFIG_VIEW_MUZZLE_SMOOTH

    offset.p = motion.Approach(offset.p, 0, rate, delta)
    offset.y = motion.Approach(offset.y, 0, rate, delta)
    offset.r = motion.Approach(offset.r, 0, rate, delta)

    muzzle.velocity:Set(angle_zero)
end

--- Reads the attachment and advances whichever of the two mechanisms this viewmodel earned.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceMuzzle(client, delta)
    local muzzle = self.muzzle

    if ( self:GetMuzzleGain(client) <= 0 ) then
        ResetTracker(muzzle, "", ATTACHMENT_NONE, MODE_NONE)
        ReleaseOffset(muzzle, delta)

        muzzle.weight = 0

        return
    end

    local vm = client:GetViewModel()

    if ( !IsValid(vm) ) then
        ResetTracker(muzzle, "", ATTACHMENT_NONE, MODE_NONE)
        ReleaseOffset(muzzle, delta)

        muzzle.weight = 0

        return
    end

    local model = vm:GetModel() or ""

    local weapon = client:GetActiveWeapon()

    if ( model != muzzle.model or vm != muzzle.viewModel or weapon != muzzle.weapon ) then
        local attachment, mode = self:FindMuzzleAttachment(vm)

        ResetTracker(muzzle, model, attachment, mode)
        muzzle.viewModel = vm
        muzzle.weapon = weapon
    end

    if ( muzzle.attachment == ATTACHMENT_NONE ) then
        ReleaseOffset(muzzle, delta)

        muzzle.weight = 0

        return
    end

    local attachment = vm:GetAttachment(muzzle.attachment)

    if ( !istable(attachment) or !isangle(attachment.Ang) ) then
        muzzle.frames = 0
        self:AdvanceMuzzleGate(vm, delta)
        ReleaseOffset(muzzle, delta)

        return
    end

    local sequence, cycle = vm:GetSequence(), vm:GetCycle()
    local bTransition = sequence != muzzle.sequence or cycle < muzzle.cycle - 0.01
    muzzle.sequence = sequence
    muzzle.cycle = cycle

    if ( bTransition and muzzle.mode == MODE_MUZZLE ) then
        muzzle.frames = 0
        muzzle.referenceFrames = 0
        muzzle.velocity:Set(angle_zero)
    end

    self:AdvanceMuzzleGate(vm, delta)

    local angles = vm:WorldToLocalAngles(attachment.Ang)

    muzzle.last:Set(muzzle.raw)
    muzzle.raw:Set(angles)
    muzzle.frames = muzzle.frames + 1

    if ( muzzle.mode == MODE_MUZZLE and muzzle.frames == 1 ) then
        muzzle.last:Set(muzzle.raw)
        ReleaseOffset(muzzle, delta)

        return
    end

    local travel = math.max(
        math.abs(math.AngleDifference(muzzle.raw.p, muzzle.last.p)),
        math.abs(math.AngleDifference(muzzle.raw.y, muzzle.last.y)),
        math.abs(math.AngleDifference(muzzle.raw.r, muzzle.last.r))
    )

    muzzle.rate = travel / math.max(delta, 0.001)

    if ( muzzle.mode == MODE_MUZZLE and muzzle.rate > MARAUTH_CONFIG_VIEW_MUZZLE_RATE_LIMIT ) then
        muzzle.rejected = muzzle.rejected + 1
        muzzle.last:Set(muzzle.raw)
        ReleaseOffset(muzzle, delta)

        return
    end

    if ( muzzle.mode == MODE_CAMERA ) then
        self:CaptureMuzzleReference(vm)
        AdvanceCameraMode(muzzle, delta)
    else
        AdvanceMuzzleMode(muzzle, delta)
    end
end

--- Samples the local viewmodel after its rendered bones are available, once per frame.
---@param vm Entity The rendered viewmodel.
---@param client Player The viewmodel owner.
function marauth.view:SampleMuzzle(vm, client)
    if ( client != LocalPlayer() or !IsValid(client) or vm != client:GetViewModel() ) then return end
    if ( !self:ShouldMove(client) or self.body.bNoclip ) then return end

    local frame = FrameNumber()
    if ( self.muzzle.sampleFrame == frame ) then return end

    self.muzzle.sampleFrame = frame
    self:AdvanceMuzzle(client, math.min(FrameTime(), 0.05))
end

--- Releases stale render samples when the viewmodel stops drawing or camera motion is disabled.
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:ReleaseMuzzleSample(client, delta)
    local muzzle = self.muzzle
    if ( self:GetMuzzleGain(client) > 0 and FrameNumber() - muzzle.sampleFrame <= 1 ) then return end

    ResetTracker(muzzle, "", ATTACHMENT_NONE, MODE_NONE)
    ReleaseOffset(muzzle, delta)
    muzzle.weight = motion.Approach(muzzle.weight, 0, MARAUTH_CONFIG_VIEW_MUZZLE_GATE_RATE, delta)
end

--- Interpolates the weighted camera rotation once per frame and applies it around the view's own axes.
---@realm client
---@param angles Angle The view angles, rotated in place.
function marauth.view:ApplyMuzzleRotation(angles)
    local muzzle = self.muzzle
    local applied = muzzle.applied
    local offset = muzzle.offset
    local scale = self:GetMuzzleGain(LocalPlayer()) * muzzle.weight * self:GetStrength()
    local limit = MARAUTH_CONFIG_VIEW_MUZZLE_LIMIT

    local frame = FrameNumber()

    if ( muzzle.appliedFrame != frame ) then
        if ( frame - muzzle.appliedFrame > 1 ) then
            applied:Set(angle_zero)
        end

        muzzle.appliedFrame = frame
        local delta = math.min(FrameTime(), 0.1)
        local rate = MARAUTH_CONFIG_VIEW_MUZZLE_OUTPUT_SMOOTH

        applied.p = motion.Approach(applied.p, math.Clamp(offset.p * scale * MARAUTH_CONFIG_VIEW_MUZZLE_PITCH, -limit, limit), rate, delta)
        applied.y = motion.Approach(applied.y, math.Clamp(offset.y * scale * MARAUTH_CONFIG_VIEW_MUZZLE_YAW, -limit, limit), rate, delta)
        applied.r = motion.Approach(applied.r, math.Clamp(offset.r * scale * MARAUTH_CONFIG_VIEW_MUZZLE_ROLL, -limit, limit), rate, delta)
    end

    if ( applied.p == 0 and applied.y == 0 and applied.r == 0 ) then return end

    angles:RotateAroundAxis(angles:Right(), applied.p)
    angles:RotateAroundAxis(angles:Up(), applied.y)
    angles:RotateAroundAxis(angles:Forward(), applied.r)
end

--- Returns the layer's state as one readable line, for the console report. This is the line to read when it is doing nothing: it names the mechanism it chose, the attachment it found, the gate, the captured rest pose and how many readings it has dropped, which between them cover every way it can be silent.
---@realm client
---@return string muzzle
function marauth.view:DescribeMuzzle()
    local muzzle = self.muzzle

    if ( self:GetMuzzleGain(LocalPlayer()) <= 0 ) then return "off, either by preference or because the weapon in hand is excluded" end
    if ( muzzle.attachment == ATTACHMENT_NONE ) then return "no camera or muzzle attachment on this viewmodel, so there is nothing to read" end

    return string.format("%s %d  gain %.2f  gate %.2f  ref %s  rate %.0f deg/s  rejected %d  applied %+.2f %+.2f %+.2f",
        muzzle.mode,
        muzzle.attachment,
        self:GetMuzzleGain(LocalPlayer()),
        muzzle.weight,
        muzzle.bReferenced and string.format("%+.1f %+.1f %+.1f", muzzle.reference.p, muzzle.reference.y, muzzle.reference.r) or "not captured",
        muzzle.rate,
        muzzle.rejected,
        muzzle.applied.p, muzzle.applied.y, muzzle.applied.r)
end
