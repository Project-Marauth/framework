local ADDON = ADDON

--- Whether the local player is in third person, the only time the steering and free-look hooks do anything.
---@return boolean bActive
local function IsThirdPerson()
    return marauth.thirdperson:IsActive()
end

--- Keeps the per-command steering and the free-look off the client while the view is first person.
ADDON.hookGates = {
    CreateMove = IsThirdPerson,
    InputMouseApply = IsThirdPerson,
}

local OCCLUSION_RADIUS = 6
local OCCLUSION_MIN = Vector(-OCCLUSION_RADIUS, -OCCLUSION_RADIUS, -OCCLUSION_RADIUS)
local OCCLUSION_MAX = Vector(OCCLUSION_RADIUS, OCCLUSION_RADIUS, OCCLUSION_RADIUS)
local AIM_TRACE_LENGTH = 2048
local FOV_MAX_PULL = 75
local SPRINT_FOV_BONUS = 15
local PITCH_CLAMP = 85
local PITCH_LOOK_SCALE = 50
local YAW_LOOK_SCALE = 50
local CROUCH_LERP_RATE = 5
local RECOIL_MULTIPLIER = 2
local LONGSWORD_AIM_RECOIL_SCALE = 0.2
local FREE_ROAM_TURN_SPEED = 360
local FREE_ROAM_TURN_SMOOTHING = 8
local HEAD_CAMERA_FORWARD = 6
local HEAD_CAMERA_UP = 8
local HEAD_BONE = "ValveBiped.Bip01_Head1"

local mathClamp = math.Clamp
local mathAngleDifference = math.AngleDifference
local mathMin = math.min
local mathAbs = math.abs
local mathExp = math.exp
local mathCos = math.cos
local mathRad = math.rad
local mathRemap = math.Remap
local mathNormalizeAngle = math.NormalizeAngle
local lerp = Lerp
local lerpVector = LerpVector
local lerpAngle = LerpAngle

-- Per-frame scratch for the camera: reused vectors, angles, trace inputs and the returned view, so CalcView allocates no tables or temporaries of its own.
local HEAD_CAMERA_OFFSET = Vector(0, 0, HEAD_CAMERA_UP)
local scratchFilterClient = nil
local scratchDesired = Vector()
local scratchOffset = Vector()
local scratchDelta = Vector()
local scratchDesiredAng = Angle()
local scratchViewAng = Angle()
local scratchView = {}

-- Occlusion / aim trace filters: ignore self plus any live player.
--- Occlusion / aim trace filter reading the local player from `scratchFilterClient`, which `ADDON:CalcView` sets each frame, so no closure is built per trace.
---@realm client
---@param ent Entity Entity the trace is testing.
---@return boolean hit False to ignore the entity, true to let the trace hit it.
local function traceFilter(ent)
    if ( ent == scratchFilterClient ) then return false end
    if ( ent:IsPlayer() and ent:Alive() ) then return false end

    return true
end

local scratchHullResult = {}
local scratchLineResult = {}
local scratchHullTrace = { mins = OCCLUSION_MIN, maxs = OCCLUSION_MAX, filter = traceFilter, mask = MASK_SOLID, output = scratchHullResult }
local scratchLineTrace = { filter = traceFilter, mask = MASK_SOLID, output = scratchLineResult }

-- Whether the head is hidden by this addon. Posing hides it too, for its first-person body, and a head hidden there is not this addon's to restore.
local bHeadHidden = false

--- Hides or restores the local player's head bone so its mesh never blocks the head camera. Compares against the bone's current scale, so the write happens only on change. Only a head this addon hid is restored.
---@realm client
---@param client Player Local player.
---@param bHidden boolean true to scale the head bone to zero.
local function setHeadHidden(client, bHidden)
    if ( !bHidden and !bHeadHidden ) then return end

    local boneIndex = client:LookupBone(HEAD_BONE)
    if ( !boneIndex ) then return end

    bHeadHidden = bHidden

    local target = bHidden and Vector(0, 0, 0) or Vector(1, 1, 1)
    if ( client:GetManipulateBoneScale(boneIndex) == target ) then return end

    client:ManipulateBoneScale(boneIndex, target)
end

local function ensureCamAng(client)
    local state = marauth.thirdperson.state
    if ( !state.camAng ) then
        state.camAng = Angle(0, 0, 0)
        state.camAng:Set(client:EyeAngles())
    end

    return state.camAng
end

--- Per-frame camera placement. Auto-bound by the addon loader as a `CalcView` hook ([src/services/addon/sh_addon.lua:8-42]).
---@realm client
---@param client Player Local player.
---@param origin Vector Engine-computed eye origin.
---@param angles Angle Engine-computed eye angles.
---@param fov number Base field of view.
---@param znear number Near clip plane.
---@param zfar number Far clip plane.
---@return table|nil view View override table with origin, angles and fov, or nil to keep the default view.
function ADDON:CalcView(client, origin, angles, fov, znear, zfar)
    if ( !marauth.thirdperson:CanOverrideView(client) ) then
        marauth.thirdperson:ResetState(client, origin, angles)
        return
    end

    local state = marauth.thirdperson.state
    local ft = mathClamp(FrameTime(), 0, 0.1)
    scratchFilterClient = client

    if ( marauth.option:Get("thirdperson.crouchSmooth", true) ) then
        local target = ( client:Crouching() or ( client:OnGround() and client:KeyDown(IN_DUCK) ) ) and 1 or 0
        state.crouchFactor = lerp(ft * CROUCH_LERP_RATE, state.crouchFactor or 0, target)
    else
        state.crouchFactor = 0
    end

    local bHead = marauth.thirdperson:GetMode() == "head"
    local bEyeAngles = marauth.thirdperson:UsesEyeAngles()

    local startPos = client:EyePos()
    if ( bHead ) then
        local headPos = marauth.thirdperson:GetHeadTransform(client)
        if ( headPos ) then
            local forwardOffset = client:EyeAngles():Forward()
            forwardOffset:Mul(HEAD_CAMERA_FORWARD)
            headPos:Add(forwardOffset)
            headPos:Add(HEAD_CAMERA_OFFSET)
            startPos = headPos
        end
    elseif ( marauth.option:Get("thirdperson.follow.head", true) ) then
        local headPos = marauth.thirdperson:GetHeadTransform(client)
        if ( headPos ) then startPos = headPos end
    end

    if ( !bHead ) then
        local duckOffset = client:GetViewOffsetDucked()
        duckOffset:Mul(0.25)
        duckOffset:Mul(state.crouchFactor)
        startPos:Sub(duckOffset)
    end

    local camAng

    if ( bEyeAngles ) then
        camAng = client:EyeAngles()
        state.camAng = nil
    else
        camAng = ensureCamAng(client)
    end

    local desiredPos = scratchDesired
    desiredPos:Set(startPos)

    if ( !bHead ) then
        local offsetX = marauth.option:Get("thirdperson.x",  25)
        local offsetY = marauth.option:Get("thirdperson.y",   0)
        local offsetZ = marauth.option:Get("thirdperson.z", -50)

        local camFwd = camAng:Forward()
        scratchOffset:Set(camFwd)
        scratchOffset:Mul(offsetZ)
        desiredPos:Add(scratchOffset)

        local camRight = camAng:Right()
        scratchOffset:Set(camRight)
        scratchOffset:Mul(offsetX)
        desiredPos:Add(scratchOffset)

        local camUp = camAng:Up()
        scratchOffset:Set(camUp)
        scratchOffset:Mul(offsetY)
        desiredPos:Add(scratchOffset)

        scratchHullTrace.start = startPos
        scratchHullTrace.endpos = desiredPos
        local occlusion = util.TraceHull(scratchHullTrace)

        if ( occlusion.Hit ) then
            desiredPos:Set(occlusion.HitPos)
            scratchOffset:Set(camFwd)
            scratchOffset:Mul(OCCLUSION_RADIUS)
            desiredPos:Sub(scratchOffset)
        end
    end

    local aimDir = client:GetAimVector()
    aimDir:Mul(AIM_TRACE_LENGTH)
    local shootPos = client:GetShootPos()
    aimDir:Add(shootPos)

    scratchLineTrace.start = shootPos
    scratchLineTrace.endpos = aimDir
    local aimTrace = util.TraceLine(scratchLineTrace)

    local desiredAng

    if ( !bHead and marauth.option:Get("thirdperson.follow.angles", true) ) then
        scratchDelta:Set(aimTrace.HitPos)
        scratchDelta:Sub(desiredPos)
        desiredAng = scratchDelta:Angle()
    else
        scratchDesiredAng:Set(camAng)
        desiredAng = scratchDesiredAng
    end

    local desiredFOV = 0
    if ( marauth.option:Get("thirdperson.follow.fov", true) ) then
        local distance = aimTrace.StartPos:Distance(aimTrace.HitPos)
        desiredFOV = mathRemap(distance / 4, 0, AIM_TRACE_LENGTH, 0, FOV_MAX_PULL)
    end

    if ( marauth.option:Get("thirdperson.sprintZoom", true) and client:IsSprinting() and client:GetVelocity():Length() > 0 ) then
        desiredFOV = desiredFOV + SPRINT_FOV_BONUS
    end

    local lerpPos = bHead and 0 or marauth.option:Get("thirdperson.lerp.pos",   5)
    local lerpAng = bHead and 0 or marauth.option:Get("thirdperson.lerp.angle", 5)
    local lerpFov = marauth.option:Get("thirdperson.lerp.fov",   5)

    state.curPos = lerpPos > 0 and lerpVector(ft * lerpPos, state.curPos or desiredPos, desiredPos) or Vector(desiredPos.x, desiredPos.y, desiredPos.z)
    state.curAng = lerpAng > 0 and lerpAngle(ft * lerpAng,  state.curAng or desiredAng, desiredAng) or Angle(desiredAng.p, desiredAng.y, desiredAng.r)
    state.curFOV = lerpFov > 0 and lerp(ft * lerpFov,       state.curFOV or 0,           desiredFOV) or desiredFOV

    scratchViewAng:Set(state.curAng)

    if ( marauth.option:Get("thirdperson.viewPunch", true) ) then
        scratchViewAng:Add(client:GetViewPunchAngles())
    end

    scratchView.origin = state.curPos
    scratchView.angles = scratchViewAng
    scratchView.fov = fov - state.curFOV

    return scratchView
end

--- Doubles Longsword recoil in third person and preserves its aiming kick in the independently steered orbit camera.
---@realm client
---@param weapon Weapon Firing weapon.
---@param offset Angle Mutable punch applied by the weapon to both view punch and eye angles.
function ADDON:LongswordRecoil(weapon, offset)
    local client = marauth.client
    if ( weapon:GetOwner() != client ) then return end
    if ( !marauth.thirdperson:CanOverrideView(client) ) then return end

    offset:Mul(RECOIL_MULTIPLIER)
    if ( marauth.thirdperson:UsesEyeAngles() ) then return end

    local camAng = ensureCamAng(client)
    camAng.p = mathClamp(mathNormalizeAngle(camAng.p + offset.p * LONGSWORD_AIM_RECOIL_SCALE), -PITCH_CLAMP, PITCH_CLAMP)
    camAng.y = mathNormalizeAngle(camAng.y + offset.y * LONGSWORD_AIM_RECOIL_SCALE)
end

--- Releases the orbit state on every frame third person is not the active camera. This cannot be left to the `CalcView` branch above: `CalcView` is a chain that stops at the first hook returning a view, the view addon owns the first-person camera and returns one, and the two are bound in unspecified order, so this addon's `CalcView` is generally never reached while the player is in first person. Without this the orbit angle survives the excursion, and re-entering third person resumes the yaw the camera was released at instead of the one the player is now looking down -- then drags the player's own eye angles back to it through `CreateMove`.
---@realm client
function ADDON:Think()
    local client = marauth.client
    local bActive = marauth.thirdperson:CanOverrideView(client)
    setHeadHidden(client, bActive and marauth.thirdperson:GetMode() == "head")
    if ( bActive ) then return end

    marauth.thirdperson:ResetState(client)
end

--- Gives the model preview copied from the local player its head back. The preview is a separate model, so the hidden head bone copied across from the player would otherwise leave the paper doll headless while head mode is active.
---@realm client
---@param panel Panel Model panel being copied into.
---@param preview Entity Preview model that received the bone manipulations.
---@param source Entity Entity the manipulations were copied from.
function ADDON:PostModelPanelCopyBones(panel, preview, source)
    if ( source != marauth.client ) then return end

    local boneIndex = preview:LookupBone(HEAD_BONE)
    if ( !boneIndex ) then return end

    preview:ManipulateBoneScale(boneIndex, Vector(1, 1, 1))
end

--- Drops the orbit state on both edges of the toggle key, so leaving third person and coming back always re-seeds from the direction the player is now facing rather than resuming the bearing the camera held when it was released. Belt and braces alongside `ADDON:Think`: the toggle is the path the bug was reported on, and handling it here means the reset does not depend on any other hook having run in between.
---@realm client
---@param bWas boolean Whether third person was enabled before the toggle.
---@param bNow boolean Whether third person is enabled after the toggle.
function ADDON:ThirdPersonToggled(bWas, bNow)
    marauth.thirdperson:ResetState(marauth.client)
end

--- Render the local player's model whenever third person is active.
---@realm client
---@param client Player Local player.
---@return boolean|nil true to force drawing the local player, or nil to keep the default.
function ADDON:ShouldDrawLocalPlayer(client)
    if ( marauth.thirdperson:CanOverrideView(client) ) then return true end
end

--- Mouse-applied free-look. Writes to `state.camAng` so the camera can swing independently of eye angles in orbit and free roam modes. In classic mode the function is a no-op and default look-rotation is used. Yields the mouse while the action wheel is open, because `InputMouseApply` stops at the first hook that returns and the wheel steers its cursor from the same deltas.
---@realm client
---@param cmd CUserCmd Active move command.
---@param x number Horizontal mouse delta.
---@param y number Vertical mouse delta.
---@param ang Angle Current view angle.
---@return boolean|nil true to suppress default look rotation, or nil to keep it.
function ADDON:InputMouseApply(cmd, x, y, ang)
    local client = marauth.client
    if ( marauth.actionwheel and marauth.actionwheel:IsOpen() ) then return end
    if ( !marauth.thirdperson:IsActive() ) then return end
    if ( marauth.thirdperson:UsesEyeAngles() ) then return end

    local camAng = ensureCamAng(client)
    camAng.p = mathClamp(mathNormalizeAngle(camAng.p + y / PITCH_LOOK_SCALE), -PITCH_CLAMP, PITCH_CLAMP)
    camAng.y = mathNormalizeAngle(camAng.y - x / YAW_LOOK_SCALE)

    return true
end

--- Turns the free roam body one frame toward a target yaw. The turn speed option caps how many degrees a second the body can swing, and the turn smoothing option eases the last part of the turn in, so the body slows as it lines up rather than stopping dead on the new bearing. Smoothing at 0 turns at a constant rate.
---@realm client
---@param bodyYaw number Current body yaw.
---@param targetYaw number Yaw the body is turning toward.
---@param ft number Clamped frame time.
---@return number yaw The body yaw after this frame.
local function turnFreeRoamBody(bodyYaw, targetYaw, ft)
    local diff = mathAngleDifference(targetYaw, bodyYaw)
    local step = marauth.option:Get("thirdperson.free.turnSpeed", FREE_ROAM_TURN_SPEED) * ft
    local smoothing = marauth.option:Get("thirdperson.free.turnSmoothing", FREE_ROAM_TURN_SMOOTHING)

    if ( smoothing > 0 ) then
        step = mathMin(step, mathAbs(diff) * ( 1 - mathExp(-smoothing * ft) ))
    end

    return bodyYaw + mathClamp(diff, -step, step)
end

--- Free roam steering: the body turns toward the direction the player is walking, measured against the camera, so holding back walks the character towards the lens and holding a side runs them across it. Pitch always follows the camera, as in orbit, so the head looks up and down with the view.
---
--- With run through turns on (the default) the player only ever travels along the way the body faces, at a speed scaled by how closely that matches the keys held: a quarter turn runs at half speed through an arc, and a full reversal turns on the spot before setting off. With it off, the wish direction is projected onto the body's own axes, so the player travels exactly where they pressed from the first frame while the body catches up.
---
--- A raised weapon (with snap when raised on), or holding attack or use, turns the body straight to the camera and moves it exactly as pressed, so shots, interactions and the entity menu land on what the player is looking at.
---@realm client
---@param client Player Local player.
---@param cmd CUserCmd Active move command.
---@param camAng Angle Free-look camera angle.
local function steerFreeRoam(client, cmd, camAng)
    local state = marauth.thirdperson.state
    local fm = cmd:GetForwardMove()
    local sm = cmd:GetSideMove()
    local bMoving = fm != 0 or sm != 0
    local bRaised = client.IsWeaponRaised and client:IsWeaponRaised() or false
    local bFaceCamera = ( bRaised and marauth.option:Get("thirdperson.snapWhenRaised", true) )
        or cmd:KeyDown(IN_ATTACK)
        or cmd:KeyDown(IN_ATTACK2)
        or cmd:KeyDown(IN_USE)

    local camYaw = Angle(0, camAng.y, 0)
    local wish = camYaw:Forward() * fm + camYaw:Right() * sm
    local bodyYaw = state.bodyYaw or cmd:GetViewAngles().y
    local wishYaw = bMoving and wish:Angle().y or bodyYaw

    if ( bFaceCamera ) then
        bodyYaw = camAng.y
    elseif ( bMoving ) then
        bodyYaw = turnFreeRoamBody(bodyYaw, wishYaw, mathClamp(FrameTime(), 0, 0.1))
    end

    state.bodyYaw = mathNormalizeAngle(bodyYaw)

    if ( !bFaceCamera and bMoving and marauth.option:Get("thirdperson.free.runThroughTurns", true) ) then
        local alignment = ( 1 + mathCos(mathRad(mathAngleDifference(wishYaw, state.bodyYaw))) ) * 0.5
        cmd:SetForwardMove(wish:Length() * alignment)
        cmd:SetSideMove(0)
    else
        local bodyAng = Angle(0, state.bodyYaw, 0)
        cmd:SetForwardMove(wish:Dot(bodyAng:Forward()))
        cmd:SetSideMove(wish:Dot(bodyAng:Right()))
    end

    cmd:SetViewAngles(Angle(camAng.p, state.bodyYaw, 0))
end

--- Eye-angle steering in orbit and free roam modes. The local player's view angles are engine-controlled and `Player:SetEyeAngles` from CalcView gets overwritten the same frame by the move-command pipeline, so the canonical write goes through `CUserCmd:SetViewAngles` here. Free roam is handed to `steerFreeRoam`; what follows is orbit.
---
--- Three rules, in order: 1. Weapon raised + snapWhenRaised: snap to camera-forward so bullets land on the reticle. 2. Moving: rotate the body to camera-forward so WASD walks where the camera looks. Foundational orbit behaviour. 3. Idle: pitch-only sync so the model can look up/down without yawing on its own.
---
--- Also rotates WASD inputs into camera-relative space - covers the single transitional frame between idle (yaw stale) and moving (yaw snapped) so the very first step doesn't go off-axis.
---@realm client
---@param cmd CUserCmd Active move command.
function ADDON:CreateMove(cmd)
    local client = marauth.client
    if ( !marauth.thirdperson:IsActive() ) then return end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then return end
    if ( marauth.thirdperson:UsesEyeAngles() ) then return end

    local mode = marauth.thirdperson:GetMode()

    local camAng = marauth.thirdperson.state.camAng
    if ( !camAng ) then return end

    if ( mode == "free" ) then
        steerFreeRoam(client, cmd, camAng)
        return
    end

    local fm = cmd:GetForwardMove()
    local sm = cmd:GetSideMove()
    local bMoving = fm != 0 or sm != 0
    local bRaised = client.IsWeaponRaised and client:IsWeaponRaised() or false
    local eyeAng = cmd:GetViewAngles()

    local diff = mathNormalizeAngle((eyeAng.y or 0) - camAng.y) / 90
    cmd:SetForwardMove(fm + sm * diff)
    cmd:SetSideMove(sm + fm * diff)

    if ( bRaised and marauth.option:Get("thirdperson.snapWhenRaised", true) ) then
        cmd:SetViewAngles(Angle(camAng.p, camAng.y, 0))
    elseif ( bMoving ) then
        cmd:SetViewAngles(Angle(camAng.p, camAng.y, 0))
    else
        eyeAng.p = camAng.p
        eyeAng.r = 0
        cmd:SetViewAngles(eyeAng)
    end
end

--- Toggle the local player's third-person camera when the rebindable toggle key (the "thirdperson.key" option, default F4) is pressed.
---@realm client
---@param client Player Local player.
---@param button number Key code of the pressed button.
function ADDON:PlayerPressedButton(client, button)
    local key = tonumber(marauth.option:Get("thirdperson.key", KEY_F4)) or KEY_F4
    if ( key > 0 and button == key ) then
        RunConsoleCommand("marauth_thirdperson_toggle")
    end
end
