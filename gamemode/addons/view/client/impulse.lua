local STEP_STIFFNESS = 260
local STEP_DAMPING = 24
local LAND_STIFFNESS = 170
local LAND_DAMPING = 22
local LAND_PITCH_STIFFNESS = 90
local LAND_PITCH_DAMPING = 17
local KICK_STIFFNESS = 260
local KICK_DAMPING = 26
local MELEE_STIFFNESS = 120
local MELEE_DAMPING = 15
local HIT_STIFFNESS = 140
local HIT_DAMPING = 18
local SHOCK_STIFFNESS = 110
local SHOCK_DAMPING = 16

local WEAPON_STIFFNESS = 150
local WEAPON_DAMPING = 19

local FOV_STIFFNESS = 200
local FOV_DAMPING = 24

local HIT_SEED = 12583

marauth.view.impulse = {
    fallSpeed = 0,
    health = 0,
    hits = 0,
    bOnGround = true,
    bCrouched = false,
    bSeeded = false,
}

--- Adds melee impulses and reload camera motion while leaving shots, draw, reload, refill and pump movement to the weapon animation, which the muzzle layer carries onto the camera.
---@realm client
---@param client Player The viewer.
---@param event string Event kind.
---@param strength number How hard, 1 being ordinary.
function marauth.view:HandleWeaponEvent(client, event, strength)
    if ( event == "swing" ) then
        self:Impulse("meleeRoll", MARAUTH_CONFIG_VIEW_SWING_ROLL * strength)
        self:Impulse("meleeYaw", MARAUTH_CONFIG_VIEW_SWING_YAW * strength)
        self:Impulse("weaponRoll", MARAUTH_CONFIG_VIEW_SWING_ROLL * strength)
    elseif ( event == "impact" ) then
        self:Impulse("kickPitch", MARAUTH_CONFIG_VIEW_IMPACT_PITCH * strength)
        self:Impulse("meleeRoll", -MARAUTH_CONFIG_VIEW_SWING_ROLL * strength * 0.5)
        self:Impulse("weaponBack", -MARAUTH_CONFIG_VIEW_IMPACT_BACK * strength)
    elseif ( event == "reload" ) then
        self:Impulse("kickPitch", MARAUTH_CONFIG_VIEW_RELOAD_PITCH)
    elseif ( event == "dryfire" ) then
        self:Impulse("weaponBack", -MARAUTH_CONFIG_VIEW_PUMP_BACK * 0.4)
    end
end

--- Drops the frame onto a foot. Called by the stride clock as it crosses each half-cycle, and scales with how hard the player is moving. The roll alternates with the foot, which is what stops a run reading as a machine bouncing on the spot: the left foot throws the frame one way and the right foot throws it back.
---@realm client
---@param bSecondFoot boolean Whether this footfall is the second of the gait cycle.
function marauth.view:Footfall(bSecondFoot)
    local body = self.body
    local weight = body.gaitWeight * self:GetStrideStrength() * Lerp(body.sights, 1, 0.5) * ( self.style.stepScale or 1 )
    if ( weight <= 0 ) then return end

    local fraction = body.fraction

    self:Impulse("stepUp", -Lerp(fraction, MARAUTH_CONFIG_VIEW_STEP_SLOW, MARAUTH_CONFIG_VIEW_STEP_FAST) * weight)
    self:Impulse("stepPitch", Lerp(fraction, MARAUTH_CONFIG_VIEW_STEP_PITCH_SLOW, MARAUTH_CONFIG_VIEW_STEP_PITCH_FAST) * weight)
    self:Impulse("stepRoll", ( bSecondFoot and -MARAUTH_CONFIG_VIEW_STEP_ROLL or MARAUTH_CONFIG_VIEW_STEP_ROLL ) * weight)
end

--- Watches the ground: the frame the player leaves it decides whether that was a jump, the frame they meet it again decides how hard they landed, and every frame between the two records the fastest they were falling. Noclip is held at the ground state throughout rather than being read, because coming out of it is otherwise a landing from however fast the player happened to be flying.
---@realm client
---@param client Player The viewer.
function marauth.view:UpdateGround(client)
    local body = self.body
    local state = self.impulse

    if ( body.bNoclip ) then
        state.fallSpeed = 0
        state.bOnGround = true

        return
    end

    local bOnGround = body.bOnGround

    if ( state.bOnGround and !bOnGround ) then
        state.fallSpeed = 0

        if ( body.velocity.z > MARAUTH_CONFIG_VIEW_JUMP_SPEED ) then
            self:Impulse("landUp", MARAUTH_CONFIG_VIEW_JUMP_IMPULSE)
            self:Impulse("landPitch", MARAUTH_CONFIG_VIEW_JUMP_PITCH)
        end
    elseif ( !state.bOnGround and bOnGround ) then
        if ( state.fallSpeed >= MARAUTH_CONFIG_VIEW_LAND_SPEED_MIN ) then
            local fraction = math.Clamp(math.Remap(state.fallSpeed, MARAUTH_CONFIG_VIEW_LAND_SPEED_MIN, MARAUTH_CONFIG_VIEW_LAND_SPEED_MAX, 0, 1), 0, 1)

            self:Impulse("landUp", -Lerp(fraction, MARAUTH_CONFIG_VIEW_LAND_IMPULSE_MIN, MARAUTH_CONFIG_VIEW_LAND_IMPULSE_MAX))
            self:Impulse("landPitch", MARAUTH_CONFIG_VIEW_LAND_PITCH * fraction)
            self:Impulse("weaponDrop", -MARAUTH_CONFIG_VIEW_LAND_IMPULSE_MIN * fraction)
            self:Impulse("fov", -MARAUTH_CONFIG_VIEW_FOV_LAND * fraction)
        end

        state.fallSpeed = 0
    end

    if ( !bOnGround ) then
        state.fallSpeed = math.max(state.fallSpeed, -body.velocity.z)
    end

    state.bOnGround = bOnGround
end

--- Watches the crouch and dips the frame when it changes.
---@realm client
function marauth.view:UpdateCrouch()
    local state = self.impulse
    local bCrouched = self.body.bCrouched

    if ( bCrouched == state.bCrouched ) then return end

    state.bCrouched = bCrouched

    self:Impulse("landUp", bCrouched and MARAUTH_CONFIG_VIEW_CROUCH_DOWN or MARAUTH_CONFIG_VIEW_CROUCH_UP)
end

--- Watches the player's health and throws the frame when it drops. Read off the health rather than off a damage hook, because damage is a server-side event and this needs to answer on the frame the client sees it.
---@realm client
---@param client Player The viewer.
function marauth.view:UpdateHits(client)
    local state = self.impulse
    local health = client:Health()

    if ( !state.bSeeded ) then
        state.bSeeded = true
        state.health = health

        return
    end

    if ( health >= state.health ) then
        state.health = health

        return
    end

    local fraction = math.Clamp(( state.health - health ) / math.max(1, client:GetMaxHealth()) / MARAUTH_CONFIG_VIEW_HIT_MAX_FRACTION, 0, 1)
    local direction = self.Drift(state.hits, HIT_SEED)

    state.health = health
    state.hits = state.hits + 1

    self:Impulse("hitPitch", MARAUTH_CONFIG_VIEW_HIT_PITCH * fraction)
    self:Impulse("hitYaw", MARAUTH_CONFIG_VIEW_HIT_YAW * fraction * direction)
    self:Impulse("hitRoll", MARAUTH_CONFIG_VIEW_HIT_ROLL * fraction * -direction)
end

--- Runs every edge detector, answers everything the weapon did this frame, and advances every spring the results live in.
---@realm client
---@param client Player The viewer.
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceImpulses(client, delta)
    self:UpdateGround(client)
    self:UpdateCrouch()
    self:UpdateHits(client)
    self:PollWeapon(client)

    local attack = self.weaponAttack
    if ( istable(attack) ) then
        self:HandleWeaponEvent(client, attack.event, attack.strength)
    end

    local queue = self.weaponEvents
    for i = 1, #queue do
        self:HandleWeaponEvent(client, queue[i].event, queue[i].strength)
    end

    self:ClearWeaponEvents()

    self:AdvanceSpring("stepUp", STEP_STIFFNESS, STEP_DAMPING, delta)
    self:AdvanceSpring("stepPitch", STEP_STIFFNESS, STEP_DAMPING, delta)
    self:AdvanceSpring("stepRoll", STEP_STIFFNESS, STEP_DAMPING, delta)
    self:AdvanceSpring("landUp", LAND_STIFFNESS, LAND_DAMPING, delta)
    self:AdvanceSpring("landPitch", LAND_PITCH_STIFFNESS, LAND_PITCH_DAMPING, delta)
    self:AdvanceSpring("kickPitch", KICK_STIFFNESS, KICK_DAMPING, delta)
    self:AdvanceSpring("meleeRoll", MELEE_STIFFNESS, MELEE_DAMPING, delta)
    self:AdvanceSpring("meleeYaw", MELEE_STIFFNESS, MELEE_DAMPING, delta)
    self:AdvanceSpring("hitPitch", HIT_STIFFNESS, HIT_DAMPING, delta)
    self:AdvanceSpring("hitYaw", HIT_STIFFNESS, HIT_DAMPING, delta)
    self:AdvanceSpring("hitRoll", HIT_STIFFNESS, HIT_DAMPING, delta)
    self:AdvanceSpring("weaponBack", WEAPON_STIFFNESS, WEAPON_DAMPING, delta)
    self:AdvanceSpring("weaponPitch", WEAPON_STIFFNESS, WEAPON_DAMPING, delta)
    self:AdvanceSpring("weaponRoll", WEAPON_STIFFNESS, WEAPON_DAMPING, delta)
    self:AdvanceSpring("weaponDrop", WEAPON_STIFFNESS, WEAPON_DAMPING, delta)
    self:AdvanceSpring("fov", FOV_STIFFNESS, FOV_DAMPING, delta)
    self:AdvanceSpring("shockForward", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
    self:AdvanceSpring("shockRight", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
    self:AdvanceSpring("shockUp", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
    self:AdvanceSpring("shockPitch", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
    self:AdvanceSpring("shockYaw", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
    self:AdvanceSpring("shockRoll", SHOCK_STIFFNESS, SHOCK_DAMPING, delta)
end

--- Lays every settled spring over the frame.
---@realm client
function marauth.view:ApplyImpulses()
    self:Add(
        self:SpringValue("shockForward"),
        self:SpringValue("shockRight"),
        self:SpringValue("landUp") + self:SpringValue("stepUp") + self:SpringValue("shockUp"),
        self:SpringValue("landPitch") + self:SpringValue("stepPitch") + self:SpringValue("kickPitch") + self:SpringValue("hitPitch") + self:SpringValue("shockPitch"),
        self:SpringValue("meleeYaw") + self:SpringValue("hitYaw") + self:SpringValue("shockYaw"),
        self:SpringValue("meleeRoll") + self:SpringValue("stepRoll") + self:SpringValue("hitRoll") + self:SpringValue("shockRoll")
    )
end
