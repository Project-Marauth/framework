marauth.addon:Require("motion")

local motion = marauth.view.motion

marauth.view.springs = marauth.view.springs or {}

local MAX_DELTA = 1 / 10

local advanceFrame = -1

local moveOutcome = "Think has not run yet"

local CLAMP_RADIUS = MARAUTH_CONFIG_VIEW_GEOMETRY_HULL
local clampTrace = {
    mask = MASK_SOLID_BRUSHONLY,
    mins = Vector(-CLAMP_RADIUS, -CLAMP_RADIUS, -CLAMP_RADIUS),
    maxs = Vector(CLAMP_RADIUS, CLAMP_RADIUS, CLAMP_RADIUS),
    output = {},
}

--- Empties one frame back to rest.
local function ResetFrame(frame)
    frame.forward = 0
    frame.right = 0
    frame.up = 0
    frame.pitch = 0
    frame.yaw = 0
    frame.roll = 0
end

marauth.view.style = marauth.view.style or {}

marauth.view.camera = { forward = 0, right = 0, up = 0, pitch = 0, yaw = 0, roll = 0 }
marauth.view.weapon = { forward = 0, right = 0, up = 0, pitch = 0, yaw = 0, roll = 0 }

--- Returns the named spring, opening one at rest the first time it is asked for.
---@realm client
---@param name string Spring name.
---@return table spring
function marauth.view:GetSpring(name)
    local spring = self.springs[name]
    if ( istable(spring) ) then return spring end

    spring = { value = 0, velocity = 0 }
    self.springs[name] = spring

    return spring
end

--- Returns where a spring currently sits, opening one at rest if nothing has asked for it yet. Reading through this rather than indexing the table directly is what stops a layer that runs before its own spring has ever been advanced from indexing a nil.
---@realm client
---@param name string Spring name.
---@return number value
function marauth.view:SpringValue(name)
    return self:GetSpring(name).value
end

--- Adds to a spring's velocity, which is how every impulse in this addon is delivered. A spring is a value with mass: it overshoots, rings and settles, which is the difference between a number changing and a thing moving.
---@realm client
---@param name string Spring name.
---@param velocity number Velocity to add, in units or degrees a second.
function marauth.view:Impulse(name, velocity)
    if ( !isstring(name) or !isnumber(velocity) or velocity == 0 ) then return end

    local spring = self:GetSpring(name)

    spring.velocity = spring.velocity + velocity
end

--- Kicks the camera's angular springs. The public way for anything outside this addon (a blast, a round landing beside you, a threat hitting the floor) to move the frame without knowing how any of this works.
---@realm client
---@param pitch number Pitch impulse in degrees a second, positive kicking the view upward.
---@param yaw? number Yaw impulse in degrees a second.
---@param roll? number Roll impulse in degrees a second.
function marauth.view:Punch(pitch, yaw, roll)
    self:Impulse("shockPitch", pitch or 0)
    self:Impulse("shockYaw", yaw or 0)
    self:Impulse("shockRoll", roll or 0)
end

--- Shoves the camera's translational springs. The companion to `Punch`, for anything that should move the body rather than turn the head.
---@realm client
---@param forward number Forward impulse in units a second.
---@param right? number Rightward impulse in units a second.
---@param up? number Upward impulse in units a second.
function marauth.view:Shove(forward, right, up)
    self:Impulse("shockForward", forward or 0)
    self:Impulse("shockRight", right or 0)
    self:Impulse("shockUp", up or 0)
end

--- Advances one spring toward rest and hands back where it now sits.
---@realm client
---@param name string Spring name.
---@param stiffness number Pull toward rest, in angular frequency squared.
---@param damping number Resistance to velocity; critical at `2 * math.sqrt(stiffness)`.
---@param delta number Seconds since the last advance.
---@return number value
function marauth.view:AdvanceSpring(name, stiffness, damping, delta)
    local spring = self:GetSpring(name)

    spring.value, spring.velocity = motion.Spring(spring.value, spring.velocity, 0, stiffness, damping, delta)

    return spring.value
end

--- Puts every spring back at rest. Called the moment something else takes the camera, so coming back to it starts from a still frame rather than from whatever was still ringing when it was taken away.
---@realm client
function marauth.view:ResetSprings()
    for _, spring in pairs(self.springs) do
        spring.value = 0
        spring.velocity = 0
    end
end

--- Adds one layer's contribution to the camera. Everything that moves the camera goes through here, which is what lets the whole set be scaled and clamped together afterwards.
---@realm client
---@param forward? number Units along the body's forward axis.
---@param right? number Units along the body's right axis.
---@param up? number Units along world up.
---@param pitch? number Degrees.
---@param yaw? number Degrees.
---@param roll? number Degrees.
function marauth.view:Add(forward, right, up, pitch, yaw, roll)
    local camera = self.camera

    camera.forward = camera.forward + ( forward or 0 )
    camera.right = camera.right + ( right or 0 )
    camera.up = camera.up + ( up or 0 )
    camera.pitch = camera.pitch + ( pitch or 0 )
    camera.yaw = camera.yaw + ( yaw or 0 )
    camera.roll = camera.roll + ( roll or 0 )
end

--- Adds one layer's contribution to the viewmodel, in the weapon's own axes.
---@realm client
---@param forward? number Units along the barrel.
---@param right? number Units across the weapon.
---@param up? number Units above the weapon.
---@param pitch? number Degrees.
---@param yaw? number Degrees.
---@param roll? number Degrees.
function marauth.view:AddWeapon(forward, right, up, pitch, yaw, roll)
    local weapon = self.weapon

    weapon.forward = weapon.forward + ( forward or 0 )
    weapon.right = weapon.right + ( right or 0 )
    weapon.up = weapon.up + ( up or 0 )
    weapon.pitch = weapon.pitch + ( pitch or 0 )
    weapon.yaw = weapon.yaw + ( yaw or 0 )
    weapon.roll = weapon.roll + ( roll or 0 )
end

--- Returns why another system owns the first-person camera this frame, or nil when this addon may compose it. Any reason is a hard release: the view hook returns nothing and every spring is put back at rest, because the owner (third person, the director, the main menu, a ragdoll, a seat that vetoes through `ShouldHeadbob`, ...) supplies its own camera and anything still ringing would fight it. Being down is deliberately not on the list: a player on the floor is the one place this addon is allowed to be loud, unless the ragdoll service takes the camera.
---@realm client
---@param client Player The viewer.
---@return string|nil reason Why the camera is owned, or nil when it is not.
function marauth.view:GetCameraOwner(client)
    if ( !IsValid(client) ) then return "no valid local player yet" end
    if ( !client:Alive() ) then return "the player is not alive" end
    if ( client:InVehicle() ) then return "the player is in a vehicle" end
    if ( client:GetViewEntity() != client ) then return "the view is coming from another entity" end
    if ( client:GetObserverMode() != OBS_MODE_NONE ) then return "the player is observing" end
    if ( client:IsUsingCamera() ) then return "the camera weapon has the view" end
    if ( client:IsPlayingTaunt() ) then return "the taunt camera has the view" end

    if ( marauth.thirdperson and marauth.thirdperson:IsActive() ) then return "third person has the view" end
    if ( marauth.director and isfunction(marauth.director.IsActive) and marauth.director:IsActive() ) then return "the director has the view" end
    if ( IsValid(marauth.ui.main) and marauth.ui.main:IsVisible() ) then return "the main menu has the view" end

    if ( hook.Run("ShouldHeadbob", client) == false ) then return "a ShouldHeadbob listener vetoed it" end

    return nil
end

--- Reports whether the camera may move at all this frame. Noclipping is not a reason to stop, but it is a reason to be almost nothing, which the body block records and the layers read. A player frozen in place keeps the view this addon composes but none of its motion.
---@realm client
---@param client Player The viewer.
---@return boolean bMove
function marauth.view:ShouldMove(client)
    local owner = self:GetCameraOwner(client)

    if ( owner != nil ) then
        moveOutcome = owner

        return false
    end

    local moveType = client:GetMoveType()

    if ( moveType == MOVETYPE_OBSERVER or moveType == MOVETYPE_NONE ) then
        moveOutcome = "the player is frozen in place"

        return false
    end

    moveOutcome = "advancing"

    return true
end

--- Returns how much of the camera motion the viewer has asked for, 0 when they have switched it off.
---@realm client
---@return number strength How far the motion is taken, 0-2.
function marauth.view:GetStrength()
    if ( !marauth.option:Get("view.motion", true) ) then return 0 end

    return math.Clamp(tonumber(marauth.option:Get("view.motionStrength", 1)) or 1, 0, 2)
end

--- Returns how much of the weapon motion the viewer has asked for, 0 when they have switched it off.
---@realm client
---@return number strength How far the motion is taken, 0-1.
function marauth.view:GetWeaponStrength()
    if ( !marauth.option:Get("view.weaponMotion", true) ) then return 0 end

    return math.Clamp(tonumber(marauth.option:Get("view.weaponMotionStrength", 1)) or 1, 0, 1)
end

--- Scales one frame by a strength preference, angles harder than translation.
---@realm client
---@param frame table Frame to scale in place.
---@param strength number Preference, 0-1.
function marauth.view:ScaleFrame(frame, strength)
    local angleScale = strength ^ MARAUTH_CONFIG_VIEW_ANGLE_EXPONENT

    frame.forward = frame.forward * strength
    frame.right = frame.right * strength
    frame.up = frame.up * strength
    frame.pitch = frame.pitch * angleScale
    frame.yaw = frame.yaw * angleScale
    frame.roll = frame.roll * angleScale
end

--- Clamps one frame as a set: the translation against the length of its own sum, the angles per channel. The limits are passed in rather than read here because the camera and the weapon do not share them and must not. An eye may not leave the head; a weapon may be moved a hand's width and canted a quarter turn, and holding it to the camera's budget is a silent way to flatten the loudest half of what this addon does.
---@realm client
---@param frame table Frame to clamp in place.
---@param translationLimit number The most the summed translation may reach, in source units.
---@param angleLimit number The most any one angular channel may reach, in degrees.
function marauth.view:ClampFrame(frame, translationLimit, angleLimit)
    local length = math.sqrt(frame.forward * frame.forward + frame.right * frame.right + frame.up * frame.up)

    if ( length > translationLimit ) then
        local scale = translationLimit / length

        frame.forward = frame.forward * scale
        frame.right = frame.right * scale
        frame.up = frame.up * scale
    end

    frame.pitch = math.Clamp(frame.pitch, -angleLimit, angleLimit)
    frame.yaw = math.Clamp(frame.yaw, -angleLimit, angleLimit)
    frame.roll = math.Clamp(frame.roll, -angleLimit, angleLimit)
end

--- Returns the world-space offset the camera frame amounts to, in the body's yaw-only axes. A camera offset is fore-and-aft along the ground rather than along the barrel, which is exactly the opposite of what forward means for the viewmodel, so the two are built from different bases on purpose.
---@realm client
---@return Vector offset
function marauth.view:GetCameraOffset()
    local camera = self.camera
    local yaw = math.rad(self.body.yaw)
    local cosYaw, sinYaw = math.cos(yaw), math.sin(yaw)

    return Vector(
        camera.forward * cosYaw + camera.right * sinYaw,
        camera.forward * sinYaw - camera.right * cosYaw,
        camera.up
    )
end

--- Holds a translation inside whatever the world will actually allow, by tracing a small hull from the untouched eye position along it and taking what got through. This is what makes every amplitude in tuning honest. Without it each layer has to be quiet enough that the worst case of eight of them summing is still inside a wall's thickness, which means the common case is far too quiet to feel; with it the sum is bounded by the geometry rather than by a guess, and a stride can be given what it deserves. Brushes only, because clipping through a crate for a fraction of a unit is invisible and stalling the camera on a passing NPC is not.
---@realm client
---@param origin Vector The untouched eye position.
---@param offset Vector The offset the stack wants applied.
---@return Vector allowed
function marauth.view:ClampToGeometry(origin, offset)
    if ( !MARAUTH_CONFIG_VIEW_GEOMETRY_CLAMP ) then return offset end

    clampTrace.start = origin
    clampTrace.endpos = origin + offset
    clampTrace.filter = LocalPlayer()

    util.TraceHull(clampTrace)

    local result = clampTrace.output
    if ( !result.Hit or result.StartSolid ) then return offset end

    return offset * result.Fraction
end

---@class MarauthViewStyle
--- How a body that is not a person's moves the camera. Every field is optional and falls back to the ordinary tuning.
---@field gaitSlow? table Stride profile at a walk, shaped like `MARAUTH_CONFIG_VIEW_GAIT_SLOW`.
---@field gaitFast? table Stride profile at a run.
---@field strideSlow? number Seconds between footfalls at a walk.
---@field strideFast? number Seconds between footfalls at a run.
---@field stepScale? number How hard a footfall drops the frame, 1 being a person.
---@field breathScale? number How deep the breathing is, 1 being a person.
---@field swayScale? number How far the frame wanders while standing, 1 being a person.

--- Asks the `MarauthGetViewStyle` hook whether the viewer's body moves differently from a person's. A listener returns a `MarauthViewStyle`, and should return the same table each time because this runs every frame.
---@realm client
---@param client Player The viewer.
function marauth.view:UpdateStyle(client)
    local style = hook.Run("MarauthGetViewStyle", client)

    self.style = istable(style) and style or {}
end

--- Advances the whole stack by one frame, at most once a frame. The order is load-bearing throughout: the body is read before anything consults it, every spring is stepped before anything reads its value, the gaze lock runs after the other camera layers because it answers the translation they have already agreed on, and the camera is scaled and clamped **before** the weapon is built: the weapon resists the camera's motion, so it has to resist the motion that will actually be applied rather than the one that was asked for. The camera-animation layer samples rendered viewmodel bones separately and is deliberately **not** summed into the six scalars, because it is a rotation rather than an offset: it is applied in `CalcView` by turning the view around its own axes, which is the only composition that survives an authored move of more than a degree or two at a pitch other than level.
---@realm client
function marauth.view:Advance()
    if ( advanceFrame == FrameNumber() ) then return end

    advanceFrame = FrameNumber()

    ResetFrame(self.camera)
    ResetFrame(self.weapon)

    local client = LocalPlayer()
    local delta = math.min(FrameTime(), MAX_DELTA)

    if ( !self:ShouldMove(client) ) then
        self:ResetSprings()

        return
    end

    self:UpdateStyle(client)
    self:UpdateBody(client, delta)
    self:AdvanceNoise(delta)

    if ( self.body.bNoclip ) then
        self:ResetSprings()
        self:ApplySway()
        self:ScaleFrame(self.camera, self:GetStrength())
        self:ClampFrame(self.camera, MARAUTH_CONFIG_VIEW_TRANSLATION_LIMIT, MARAUTH_CONFIG_VIEW_ANGLE_LIMIT)

        return
    end

    self:AdvanceGait(delta)
    self:AdvanceInertia(client, delta)
    self:AdvanceClearance(client, delta)
    self:ReleaseMuzzleSample(client, delta)
    self:AdvanceImpulses(client, delta)
    self:AdvanceLens(delta)

    self:ApplyGait()
    self:ApplyBreath()
    self:ApplySway()
    self:ApplyInertia()
    self:ApplyPitchLag()
    self:ApplyImpulses()

    hook.Run("MarauthAddViewMotion", client, delta)

    self:ApplyGazeLock()

    self:ScaleFrame(self.camera, self:GetStrength())
    self:ClampFrame(self.camera, MARAUTH_CONFIG_VIEW_TRANSLATION_LIMIT, MARAUTH_CONFIG_VIEW_ANGLE_LIMIT)
    self:HoldAimForSights()

    self:ApplyWeapon(delta)

    self:ScaleFrame(self.weapon, self:GetWeaponStrength())
    self:ClampFrame(self.weapon, MARAUTH_CONFIG_VIEW_WEAPON_TRANSLATION_LIMIT, MARAUTH_CONFIG_VIEW_WEAPON_ANGLE_LIMIT)
    self:HoldWeaponForSights()
end

--- Takes the camera's pitch and yaw away as the player goes down the sights. The viewmodel is drawn from the view, so any angle the camera adds turns the sight picture off the line the bullets actually leave on, and a sight that wanders off the point of impact reads as an inaccurate weapon. Roll is left alone, because turning around the view's own axis keeps the centre of the screen where it was.
---@realm client
function marauth.view:HoldAimForSights()
    local hold = 1 - self.body.sights * MARAUTH_CONFIG_VIEW_SIGHTS_AIM_HOLD
    local camera = self.camera

    camera.pitch = camera.pitch * hold
    camera.yaw = camera.yaw * hold
end

--- Takes the weapon frame away as the player goes down the sights, so the sights sit exactly where the weapon base aligned them.
---@realm client
function marauth.view:HoldWeaponForSights()
    local hold = 1 - self.body.sights * MARAUTH_CONFIG_VIEW_SIGHTS_WEAPON_HOLD
    if ( hold >= 1 ) then return end

    self:ScaleFrame(self.weapon, math.max(hold, 0))
end

--- Hands the view to the weapon in hand before anything else touches it. The framework's `GM:CalcView` does not call a weapon's own `CalcView`, so without this a base that animates the camera from its viewmodel (the longsword camera attachment, the medical tool's camera track) would lose that animation whenever this addon holds the view.
---@param client Player The viewer.
---@param view table The view being built, edited in place.
local function DelegateWeaponView(client, view)
    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) or !isfunction(weapon.CalcView) ) then return end

    local weaponOrigin, weaponAngles, weaponFOV = weapon:CalcView(client, view.origin, view.angles, view.fov)

    if ( isvector(weaponOrigin) ) then view.origin = weaponOrigin end
    if ( isangle(weaponAngles) ) then view.angles = weaponAngles end
    if ( isnumber(weaponFOV) ) then view.fov = weaponFOV end
end

--- Builds the first-person view: the weapon's own camera first, then this addon's offsets on top of it, then `MarauthAdjustFirstPersonView` for every later effect (exhaustion, sickness, sanity, the entity menu focus, ...). Returns nothing at all when another system owns the camera, so the `CalcView` chain reaches that system's own listener. The view is still composed with the motion switched off, because the weapon delegation and the adjust hook are not motion and must not depend on it. The snapshot is taken before the weapon runs, so a weapon that moves the eye somewhere else entirely reads as owning the view and keeps it without this addon's motion laid over it.
---@realm client
---@param client Player The viewer.
---@param origin Vector The engine's view position.
---@param angles Angle The engine's view angles.
---@param fov number Field of view.
---@return table|nil view
function marauth.view:CalcView(client, origin, angles, fov)
    local owner = self:GetCameraOwner(client)

    if ( owner != nil ) then
        self:SetViewOutcome("released, " .. owner)

        return
    end

    self:SnapshotView(origin, angles)

    local view = { origin = Vector(origin), angles = Angle(angles), fov = fov }

    DelegateWeaponView(client, view)

    if ( self:GetStrength() <= 0 ) then
        self:SetViewOutcome("composed without motion, the viewer has switched camera motion off")
    elseif ( self:IsViewOwned(view) ) then
        self:SetViewOutcome("composed without motion, the weapon in hand moved the view somewhere else")
    else
        self:SetViewOutcome("applied")
        self:ApplyMotion(view, fov)
    end

    hook.Run("MarauthAdjustFirstPersonView", client, view)

    return view
end

--- Lays the composed camera frame over a view: the translation held inside the world's geometry, the weapon's camera animation turned around the view's own axes, the six angular scalars and the lens.
---@realm client
---@param view table The view being built, edited in place.
---@param fov number The engine's field of view, used when the view carries none.
function marauth.view:ApplyMotion(view, fov)
    local camera = self.camera
    local pitchLimit = MARAUTH_CONFIG_VIEW_PITCH_LIMIT
    local animated = Angle(view.angles.p, view.angles.y, view.angles.r)

    self:ApplyMuzzleRotation(animated)

    view.origin = view.origin + self:ClampToGeometry(view.origin, self:GetCameraOffset())
    view.angles = Angle(
        math.Clamp(animated.p + camera.pitch, -pitchLimit, pitchLimit),
        animated.y + camera.yaw,
        animated.r + camera.roll
    )
    view.fov = math.Clamp(( view.fov or fov ) + self:GetFovOffset(), 1, 179)
end

--- Prints every live channel, so the whole stack can be read off the console while it is moving.
---@realm client
function marauth.view:Report()
    local camera, weapon, body = self.camera, self.weapon, self.body

    marauth.util:Print("View motion at " .. string.format("%.2f", self:GetStrength()) .. " camera, " .. string.format("%.2f", self:GetWeaponStrength()) .. " weapon.")
    marauth.util:Print(string.format("  camera   fwd %+.3f  rgt %+.3f  up %+.3f  pit %+.3f  yaw %+.3f  rol %+.3f", camera.forward, camera.right, camera.up, camera.pitch, camera.yaw, camera.roll))
    marauth.util:Print(string.format("  weapon   fwd %+.3f  rgt %+.3f  up %+.3f  pit %+.3f  yaw %+.3f  rol %+.3f", weapon.forward, weapon.right, weapon.up, weapon.pitch, weapon.yaw, weapon.roll))
    marauth.util:Print(string.format("  body     speed %.1f  fraction %.2f  exertion %.2f  stamina %.2f  hold %.2f  yaw %.1f", body.speed, body.fraction, body.exertion, body.stamina, body.hold, body.yaw))
    marauth.util:Print("  advance  " .. moveOutcome .. ( advanceFrame < 0 and " (Think has never reached Advance)" or "" ))
    marauth.util:Print("  camview  " .. self:DescribeView())
    marauth.util:Print("  hooks    CalcView: " .. self:DescribeListeners("CalcView"))
    marauth.util:Print("           MarauthAdjustViewModelView: " .. self:DescribeListeners("MarauthAdjustViewModelView"))
    marauth.util:Print("  state    " .. self:DescribeState())
    marauth.util:Print("  stride   " .. self:DescribeGait())
    marauth.util:Print("  inertia  " .. self:DescribeInertia())
    marauth.util:Print("  handling " .. self:DescribeWeapon())
    marauth.util:Print("  muzzle   " .. self:DescribeMuzzle())
    marauth.util:Print("  clear    " .. self:DescribeClearance())
    marauth.util:Print("  lens     " .. self:DescribeLens())
end

local VIEW_MODES = { "hooks" }

--- Offers the modes the command takes, filtered by what has been typed so far.
local function SuggestViewModes(command, argumentString)
    local needle = string.lower(string.Trim(argumentString))
    local suggestions = {}

    for i = 1, #VIEW_MODES do
        local mode = VIEW_MODES[i]

        if ( needle == "" or string.StartsWith(mode, needle) ) then
            suggestions[#suggestions + 1] = command .. " " .. mode
        end
    end

    return suggestions
end

concommand.Add("marauth_view", function(_, _, arguments)
    if ( string.lower(arguments[1] or "") == "hooks" ) then
        marauth.view:ReportListeners("CalcView")
        marauth.view:ReportListeners("MarauthAdjustViewModelView")

        return
    end

    marauth.view:Report()
end, SuggestViewModes, "Prints the live value of every camera and viewmodel channel, the body state behind them and the weapon event in flight. Pass \"hooks\" to list everything competing for the view and where each one came from.")
