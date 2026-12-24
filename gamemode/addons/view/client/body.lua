marauth.addon:Require("motion")

local motion = marauth.view.motion

marauth.view.body = {
    velocity = Vector(),
    speed = 0,
    speed2D = 0,
    fraction = 0,
    sprintFraction = 0,
    yaw = 0,
    pitch = 0,
    exertion = 0,
    stamina = 1,
    gaitWeight = 0,
    sights = 0,
    hold = 0,
    holdTime = 0,
    bHolding = false,
    bOnGround = true,
    bCrouched = false,
    bLadder = false,
    bSwimming = false,
    bMoving = false,
    bSprinting = false,
    bNoclip = false,
}

local lastSpend = 0

local bExhausted = false

--- True when the player is asking for a held breath and has something left to hold it with. Deliberately not gated on being down the sights: no stock weapon has sights, and steadying the frame is worth having whether or not the weapon in hand knows what aiming is.
local function WantsHold(client, body)
    if ( bExhausted ) then return false end
    if ( body.stamina <= 0 ) then return false end
    if ( !client:KeyDown(MARAUTH_CONFIG_VIEW_HOLD_KEY) ) then return false end

    return !body.bNoclip and !body.bSwimming
end

--- Advances the held breath and spends stamina on it. A hold that runs out rather than being released ends in a gasp, which is delivered as spring velocity like every other impulse in the addon and is the only thing that tells a player they held it too long.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceHold(client, delta)
    local body = self.body

    if ( !client:KeyDown(MARAUTH_CONFIG_VIEW_HOLD_KEY) ) then
        bExhausted = false
    end

    local bWants = WantsHold(client, body)

    if ( bWants ) then
        body.holdTime = body.holdTime + delta
        body.stamina = math.max(0, body.stamina - MARAUTH_CONFIG_VIEW_HOLD_DRAIN * delta)
        lastSpend = CurTime()

        if ( body.holdTime >= MARAUTH_CONFIG_VIEW_HOLD_MAX or body.stamina <= 0 ) then
            bExhausted = true
        end
    else
        if ( body.bHolding and bExhausted ) then
            self:Impulse("landPitch", MARAUTH_CONFIG_VIEW_HOLD_GASP_PITCH)
            self:Impulse("landUp", MARAUTH_CONFIG_VIEW_HOLD_GASP_UP)
        end

        body.holdTime = 0
    end

    body.bHolding = bWants
    body.hold = motion.Approach(body.hold, bWants and 1 or 0, bWants and MARAUTH_CONFIG_VIEW_HOLD_RATE or MARAUTH_CONFIG_VIEW_HOLD_RELEASE_RATE, delta)
end

--- Advances exertion and stamina. Exertion tracks the gait fraction with a fast rise and a slow fall; stamina drains only while the player is genuinely sprinting and recovers after a pause, so a controller that spends it on a vault or a slide can simply subtract from it and everything downstream answers.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceExertion(delta)
    local body = self.body
    local target = body.bMoving and body.fraction or 0
    local rate = target > body.exertion and MARAUTH_CONFIG_VIEW_EXERTION_RISE or MARAUTH_CONFIG_VIEW_EXERTION_FALL

    body.exertion = motion.Approach(body.exertion, target, rate, delta)

    if ( body.sprintFraction > 0 and body.bMoving ) then
        body.stamina = math.max(0, body.stamina - MARAUTH_CONFIG_VIEW_STAMINA_DRAIN * body.sprintFraction * delta)
        lastSpend = CurTime()
    elseif ( CurTime() - lastSpend > MARAUTH_CONFIG_VIEW_STAMINA_RECOVER_DELAY ) then
        body.stamina = math.min(1, body.stamina + MARAUTH_CONFIG_VIEW_STAMINA_RECOVER * delta)
    end
end

--- Blends walking and running from measured speed against the player's replicated locomotion pace.
---@realm client
---@param client Player The viewer.
---@param speed number Measured locomotion speed.
---@return number fraction Walking-to-running blend from zero to one.
function marauth.view:GetGaitFraction(client, speed)
    local walkSpeed = client:GetWalkSpeed()
    local runSpeed = math.max(walkSpeed + 1, client:GetRunSpeed())

    return math.Clamp(( speed - walkSpeed ) / ( runSpeed - walkSpeed ), 0, 1)
end

--- Scales stride strength through acceleration and braking, including movement below the full crouched walking pace.
---@realm client
---@param client Player The viewer.
---@param body table This frame's measured movement state.
---@return number weight Stride weight from zero to one.
function marauth.view:GetGaitWeight(client, body)
    if ( !body.bMoving ) then
        return 0
    end

    local pace = client:GetWalkSpeed()
    local speed = ( body.bLadder or body.bSwimming ) and body.speed or body.speed2D

    if ( body.bCrouched ) then
        pace = pace * client:GetCrouchedWalkSpeed()
    end

    return math.Clamp(speed / math.max(pace, 1), 0, 1)
end

--- Reads measured locomotion once per frame and lets the movement controller refine its mode before advancing camera responses.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:UpdateBody(client, delta)
    local body = self.body
    local velocity = client:GetVelocity()
    local moveType = client:GetMoveType()
    local angles = client:EyeAngles()

    body.velocity = velocity
    body.speed = velocity:Length()
    body.speed2D = velocity:Length2D()
    body.yaw = angles.y
    body.pitch = angles.p
    body.bNoclip = moveType == MOVETYPE_NOCLIP
    body.bLadder = moveType == MOVETYPE_LADDER
    body.bOnGround = client:OnGround()
    body.bCrouched = client:Crouching()
    body.bSwimming = client:WaterLevel() >= 2
    local locomotionSpeed = ( body.bLadder or body.bSwimming ) and body.speed or body.speed2D
    body.bMoving = !body.bNoclip and locomotionSpeed > MARAUTH_CONFIG_VIEW_GAIT_FLOOR and ( body.bOnGround or body.bLadder or body.bSwimming )
    body.fraction = self:GetGaitFraction(client, locomotionSpeed)
    body.bSprinting = !body.bNoclip and body.speed2D > Lerp(MARAUTH_CONFIG_VIEW_SPRINT_THRESHOLD, client:GetWalkSpeed(), client:GetRunSpeed())
    body.movementMode = nil
    body.sights = self:GetSightFraction(client)

    self:BridgeMovement(client, body)

    body.sprintFraction = body.bSprinting and body.fraction or 0

    self:AdvanceExertion(delta)
    self:AdvanceHold(client, delta)

    body.gaitWeight = motion.Approach(body.gaitWeight, self:GetGaitWeight(client, body), MARAUTH_CONFIG_VIEW_GAIT_WEIGHT_RATE, delta)
end

--- Returns the body's state as one readable line, for the console report.
---@realm client
---@return string state
function marauth.view:DescribeState()
    local body = self.body
    local parts = {}

    parts[#parts + 1] = body.bMoving and "moving" or "still"

    if ( body.bNoclip ) then parts[#parts + 1] = "noclip" end
    if ( body.bOnGround ) then parts[#parts + 1] = "grounded" end
    if ( !body.bOnGround and !body.bLadder and !body.bSwimming and !body.bNoclip ) then parts[#parts + 1] = "airborne" end
    if ( body.bCrouched ) then parts[#parts + 1] = "crouched" end
    if ( body.bLadder ) then parts[#parts + 1] = "ladder" end
    if ( body.bSwimming ) then parts[#parts + 1] = "swimming" end
    if ( body.bSprinting ) then parts[#parts + 1] = "sprinting" end
    if ( body.bHolding ) then parts[#parts + 1] = string.format("holding breath %.1fs", body.holdTime) end

    return table.concat(parts, ", ")
end
