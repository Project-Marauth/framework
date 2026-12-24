marauth.addon:Require("motion")

local motion = marauth.view.motion

marauth.view.weaponLag = {
    up = 0,
    right = 0,
    sprint = 0,
    dragRight = 0,
    dragForward = 0,
    dragUp = 0,
}

--- Advances the low ready and the velocity drag, both of which are states rather than events and so cannot live in the spring stack.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceWeaponPose(delta)
    local body = self.body
    local lag = self.weaponLag
    local bLowReady = body.bSprinting and body.bMoving and body.bOnGround and body.sights < 0.5

    lag.sprint = motion.Approach(lag.sprint, bLowReady and body.sprintFraction or 0, MARAUTH_CONFIG_VIEW_VM_SPRINT_RATE, delta)

    local velocity = body.velocity
    local angles = Angle(body.pitch, body.yaw, 0)
    local limit = MARAUTH_CONFIG_VIEW_VM_DRAG_LIMIT
    local drag = MARAUTH_CONFIG_VIEW_VM_DRAG * Lerp(body.sights, 1, MARAUTH_CONFIG_VIEW_VM_ADS_SETTLE)

    lag.dragRight = motion.Approach(lag.dragRight, math.Clamp(-velocity:Dot(angles:Right()) * drag, -limit, limit), MARAUTH_CONFIG_VIEW_VM_DRAG_RATE, delta)
    lag.dragForward = motion.Approach(lag.dragForward, math.Clamp(-velocity:Dot(angles:Forward()) * drag, -limit, limit), MARAUTH_CONFIG_VIEW_VM_DRAG_RATE, delta)
    lag.dragUp = motion.Approach(lag.dragUp, math.Clamp(velocity:Dot(angles:Up()) * drag, -limit, limit), MARAUTH_CONFIG_VIEW_VM_DRAG_RATE, delta)
end

--- Builds the viewmodel's six scalars: the stride it resists, the turn it trails, the velocity it hangs behind, the breath it carries, the low ready it drops into and the springs its own events are ringing in. The camera it resists is the one that will actually be applied (already scaled by the viewer's preference and already clamped) rather than the one the layers asked for. Building the weapon before that is why a viewer with camera motion switched off would otherwise watch their gun sway against a stride that was not on screen.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:ApplyWeapon(delta)
    local body = self.body
    local camera = self.camera
    local inertia = self.inertia
    local lag = self.weaponLag
    local settle = Lerp(body.sights, 1, MARAUTH_CONFIG_VIEW_VM_ADS_SETTLE)
    local rollScale = self:GetRollScale()

    self:AdvanceWeaponPose(delta)

    lag.up = motion.Approach(lag.up, camera.up, MARAUTH_CONFIG_VIEW_VM_LAG_RATE, delta)
    lag.right = motion.Approach(lag.right, camera.right, MARAUTH_CONFIG_VIEW_VM_LAG_RATE, delta)

    local breath = math.sin(self.rhythm.breath * 2 * math.pi) * ( 1 + body.exertion ) * Lerp(body.hold, 1, MARAUTH_CONFIG_VIEW_HOLD_BREATH_SCALE)
    local sprint = lag.sprint

    self:AddWeapon(
        self:SpringValue("weaponBack") + lag.dragForward + sprint * MARAUTH_CONFIG_VIEW_VM_SPRINT_FORWARD,
        -( camera.right - lag.right ) * MARAUTH_CONFIG_VIEW_VM_COUNTER_BOB + inertia.turn * MARAUTH_CONFIG_VIEW_VM_SWAY_RIGHT * settle + lag.dragRight,
        -( camera.up - lag.up ) * MARAUTH_CONFIG_VIEW_VM_COUNTER_BOB + self:SpringValue("weaponDrop") + lag.dragUp + breath * MARAUTH_CONFIG_VIEW_VM_BREATH_UP - sprint * MARAUTH_CONFIG_VIEW_VM_SPRINT_LOWER,
        self:SpringValue("weaponPitch") + inertia.lean * MARAUTH_CONFIG_VIEW_VM_SWAY_PITCH * settle + breath * MARAUTH_CONFIG_VIEW_VM_BREATH_PITCH + sprint * MARAUTH_CONFIG_VIEW_VM_SPRINT_PITCH,
        -inertia.turn * MARAUTH_CONFIG_VIEW_VM_SWAY_YAW * settle + sprint * MARAUTH_CONFIG_VIEW_VM_SPRINT_YAW,
        self:SpringValue("weaponRoll") + ( -inertia.turn * MARAUTH_CONFIG_VIEW_VM_SWAY_ROLL + inertia.strafe * MARAUTH_CONFIG_VIEW_VM_STRAFE_ROLL ) * settle * rollScale + sprint * MARAUTH_CONFIG_VIEW_VM_SPRINT_ROLL
    )

    self:ApplyClearance()
end

--- Places the viewmodel offsets in the weapon's own axes, on top of the placement the animation service already resolved: the weapon's own `GetViewModelPosition` and `CalcViewModelView`, then the lowered-weapon tilt. Consumed through the `MarauthAdjustViewModelView` extension point ([src/services/animation/cl_viewmodel.lua](../../../src/services/animation/cl_viewmodel.lua)). These offsets use the weapon's pitched axes rather than the body's yaw-only ones. A viewmodel is held in front of the face and turns with it, so along-the-barrel is what forward means here, which is exactly not what it means for the camera.
---@realm client
---@param pos Vector View model position resolved so far.
---@param ang Angle View model angles resolved so far.
---@return Vector|nil pos Adjusted position, or nil when weapon motion is off.
---@return Angle|nil ang Adjusted angles.
function marauth.view:ApplyViewModel(pos, ang)
    if ( self:GetWeaponStrength() <= 0 ) then return end
    if ( !isvector(pos) or !isangle(ang) ) then return end

    local frame = self.weapon
    local forward, right, up = ang:Forward(), ang:Right(), ang:Up()

    return Vector(
        pos.x + forward.x * frame.forward + right.x * frame.right + up.x * frame.up,
        pos.y + forward.y * frame.forward + right.y * frame.right + up.y * frame.up,
        pos.z + forward.z * frame.forward + right.z * frame.right + up.z * frame.up
    ), Angle(ang.p + frame.pitch, ang.y + frame.yaw, ang.r + frame.roll)
end
