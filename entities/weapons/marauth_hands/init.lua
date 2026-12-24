AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")
include("sv_attached_carry.lua")

util.AddNetworkString("marauth.hands.reset")

--- Detaches held props before the engine removes a disconnecting player's children.
---@param client Player
local function ReleaseDisconnectedCarry(client)
    local hands = client:GetWeapon("marauth_hands")

    if ( IsValid(hands) and hands.axAttachedCarry ) then
        hands:Reset()
    end
end

hook.Add("PlayerDisconnected", "marauth.hands.attachedCarry", ReleaseDisconnectedCarry)

--- Resolves the physics prop the owner is aiming at when the use key should hand it to the hands instead of the engine pickup.
---@param client Player
---@param hands Entity The owner's marauth_hands weapon.
---@return Entity|nil entity
local function ResolveUsePickup(client, hands)
    local trace = client:GetEyeTrace()
    local entity = trace.Entity

    if ( !IsValid(entity) or entity:GetMoveType() != MOVETYPE_VPHYSICS ) then return end
    if ( entity.Use != FindMetaTable("Entity").Use ) then return end
    if ( marauth.entityMenu and marauth.entityMenu:Supports(client, marauth.entityMenu:ResolveTarget(entity)) ) then return end
    if ( !hands:CanPickupTarget(entity, trace.HitPos) ) then return end

    return entity
end

--- Draws the hands if needed, then grabs whatever the owner is still aiming at once the weapon is active.
---@param client Player
---@param hands Entity The owner's marauth_hands weapon.
local function PickupAfterDeploy(client, hands)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(hands) or !client:Alive() ) then return end
    if ( client:GetActiveWeapon() != hands ) then return end

    local entity = ResolveUsePickup(client, hands)
    if ( !IsValid(entity) ) then return end

    hands:TryPickupEntity(entity)
end

--- Turns the use key on a loose prop into a hands pickup, switching to the hands first when another weapon is out.
---@param client Player
---@param key number
local function HandleUsePickup(client, key)
    if ( key != IN_USE or !client:Alive() or !client:GetCharacter() ) then return end

    local hands = client:GetWeapon("marauth_hands")
    if ( !IsValid(hands) or hands:IsCarrying() ) then return end
    if ( !IsValid(ResolveUsePickup(client, hands)) ) then return end

    if ( client:GetActiveWeapon() == hands ) then
        PickupAfterDeploy(client, hands)
        return
    end

    client:SelectWeapon("marauth_hands")

    timer.Simple(0.1, function()
        PickupAfterDeploy(client, hands)
    end)
end

hook.Add("KeyPress", "marauth.hands.usePickup", HandleUsePickup)

--- Stops the engine pickup so the hands are the only way to lift a prop with the use key.
hook.Add("AllowPlayerPickup", "marauth.hands.blockEnginePickup", function(client, entity)
    return false
end)

--- Handles the sender's look-up release gesture through normal drop permissions and any authored placement sequence.
net.Receive("marauth.hands.reset", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) or weapon:GetClass() != "marauth_hands" ) then return end

    weapon:Drop(false)
end)

-- Distance (units, squared) the carried entity may drift from the hands before the carry is abandoned. Covers what the constraint cannot: the prop wedged behind world geometry that the player then walked away from.
local CARRY_BREAK_DISTANCE_SQR = 40000

-- How often (seconds) the drift and stood-on checks run. Both walk entity lists, and neither needs answering every tick.
local CARRY_CHECK_INTERVAL = 1
local STAND_CHECK_INTERVAL = 0.1

--- Speed the carried entity's target transform is eased toward the hands. Ragdolls lag further behind on purpose: they carry a physics object per bone, and snapping one of them onto the aim point flings the rest.
---@realm server
---@param entity Entity Entity being carried.
---@return number lerpSpeed
function SWEP:CalcLerpSpeed(entity)
    if ( entity:IsRagdoll() ) then
        return 4
    end

    return 8
end

function SWEP:Think()
    self:UpdateRaiseState()
    self:UpdateCarry()
end

--- Drags the invisible carry prop (and through the constraint, the entity welded to it) to the point the owner is aiming at, and abandons the carry once the entity has drifted too far or a player has climbed onto it.
---@realm server
function SWEP:UpdateCarry()
    local owner = self:GetOwner()

    if ( !marauth.util:IsValidPlayer(owner) or !owner:Alive() or owner:GetActiveWeapon() != self ) then
        self:Reset()
        return
    end

    if ( !self:CheckValidity() ) then return end

    local selfTable = self:GetTable()

    if ( selfTable.axAttachedCarry ) then return end

    local curTime = CurTime()

    if ( curTime > ( selfTable.nextCarryCheck or 0 ) ) then
        selfTable.nextCarryCheck = curTime + CARRY_CHECK_INTERVAL

        local diff = self:GetPos() - selfTable.axHoldingEntity:GetPos()
        if ( diff:Dot(diff) > CARRY_BREAK_DISTANCE_SQR ) then
            self:Reset()

            return
        end
    end

    if ( curTime > ( selfTable.nextStandCheck or 0 ) ) then
        selfTable.nextStandCheck = curTime + STAND_CHECK_INTERVAL

        if ( self:IsEntityStoodOn(selfTable.axHoldingEntity) ) then
            self:Reset()

            return
        end
    end

    local carry = selfTable.axCarry
    local frameTime = FrameTime()
    local profile = carry.carryProfile or {}
    local lerpSpeed = profile.lerpSpeed or self:CalcLerpSpeed(selfTable.axHoldingEntity)

    local fraction = math.Clamp(frameTime * lerpSpeed, 0, 1)
    local targetPos = owner:EyePos() + owner:GetAimVector() * carry.distance + Vector(0, 0, profile.heightOffset or 0)
    local targetAng = owner:GetAngles()
    if ( carry.preferedAngle or profile.bUpright ) then
        targetAng.p = 0
    end

    if ( profile.bUpright ) then
        targetAng.r = 0
    end

    if ( profile.angleOffset ) then
        local _, worldAngles = LocalToWorld(vector_origin, profile.angleOffset, vector_origin, targetAng)

        targetAng = worldAngles
    end

    local gripPos, gripAng = hook.Run("GetHandsCarryTransform", self, selfTable.axHoldingEntity, owner)

    if ( isvector(gripPos) and isangle(gripAng) and owner:EyePos():DistToSqr(gripPos) <= 128 ^ 2 ) then
        targetPos, targetAng = gripPos, gripAng
        fraction = 1
    end

    carry.lerpPos = LerpVector(fraction, carry.lerpPos or targetPos, targetPos)
    carry.lerpAng = LerpAngle(fraction, carry.lerpAng or targetAng, targetAng)
    carry:SetPos(carry.lerpPos)
    carry:SetAngles(carry.lerpAng)

    selfTable.axHoldingEntity:PhysWake()
end

--- Picks up a visible entity through the active hands, including all ordinary carry permissions.
---@realm server
---@param entity Entity
---@return boolean bPickedUp
function SWEP:TryPickupEntity(entity)
    local owner = self:GetOwner()

    if ( !marauth.util:IsValidPlayer(owner) or !owner:Alive() or !owner:GetCharacter()
        or owner:GetActiveWeapon() != self or !marauth.inventory:CanInteract(owner) or !IsValid(entity) ) then
        return false
    end

    local trace = util.TraceLine({
        start = owner:GetShootPos(),
        endpos = entity:WorldSpaceCenter(),
        filter = owner,
        mask = MASK_SHOT,
    })

    if ( trace.StartSolid or !trace.Hit or trace.Entity != entity ) then
        return false
    end

    local bPickedUp = self:Pickup(trace)

    if ( bPickedUp ) then
        local delay = self:GetPickupDelay(entity)

        self:SetNextPrimaryFire(CurTime() + delay)
        self:SetNextSecondaryFire(CurTime() + delay)
    end

    return bPickedUp
end

--- Builds a validated carry rig for ordinary grabs and external pickup requests.
---@realm server
---@param traceData? table Eye trace the grab was resolved from; re-traced when omitted.
---@return boolean bPickedUp
function SWEP:Pickup(traceData)
    local selfTable = self:GetTable()

    if ( IsValid(selfTable.axHoldingEntity) ) then return false end

    if ( selfTable.axHoldingEntity or selfTable.axCarry or selfTable.axConstraint or selfTable.axAttachedCarry ) then
        self:Reset()
    end

    local client = self:GetOwner()

    if ( !marauth.util:IsValidPlayer(client) or client:GetActiveWeapon() != self ) then return false end

    traceData = traceData or client:GetEyeTrace(MASK_SHOT)

    local entity = traceData.Entity

    if ( !self:CanPickupTarget(entity, traceData.HitPos) ) then return false end

    local clearance = util.TraceLine({start = client:GetShootPos(), endpos = traceData.HitPos, filter = client, mask = MASK_SHOT})

    if ( clearance.StartSolid or ( clearance.Hit and clearance.Entity != entity ) ) then return false end

    local holdingPhysicsObject = entity:GetPhysicsObject()
    local profile = self:GetCarryProfile(entity)

    if ( profile.attachment ) then
        return self:PickupAttachedEntity(entity, profile.attachment)
    end

    local carry = ents.Create("prop_physics")
    if ( !IsValid(carry) ) then return false end

    self.axHoldingEntity = entity
    self.axCarry = carry

    local pos = profile.localGrip and entity:LocalToWorld(profile.localGrip) or traceData.HitPos

    carry.carryProfile = profile

    if ( next(profile) != nil ) then
        carry.lerpPos = pos
    end

    carry:SetPos(pos)
    carry:SetModel("models/weapons/w_bugbait.mdl")
    carry:SetNoDraw(true)
    carry:DrawShadow(false)
    carry:SetHealth(999)
    carry:SetOwner(entity:GetOwner())
    carry:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    carry:SetSolid(SOLID_NONE)

    carry.distance = profile.distance or math.min(64, client:GetShootPos():Distance(pos))

    -- Holding the walk key while grabbing pins the entity at its own angles instead of turning it to face the character, for lining a prop up against something. The reload key used to do this and cannot any more: it is the raise toggle, and the hands are usable lowered now.
    local preferredAngles = hook.Run("GetPreferredCarryAngles", entity)
    if ( client:KeyDown(IN_WALK) and !preferredAngles ) then
        preferredAngles = angle_zero
    end

    if ( profile.angleOffset or profile.bUpright ) then
        carry:SetAngles(entity:GetAngles())
    elseif ( preferredAngles ) then
        local entityAngle = entity:GetAngles()
        local grabAngle = entity:GetAngles()

        carry.preferedAngle = entity:GetAngles()

        grabAngle:RotateAroundAxis(entityAngle:Right(), preferredAngles[1])
        grabAngle:RotateAroundAxis(entityAngle:Up(), preferredAngles[2])
        grabAngle:RotateAroundAxis(entityAngle:Forward(), preferredAngles[3])

        carry:SetAngles(grabAngle)
    else
        carry:SetAngles(client:GetAngles())
    end

    if ( next(profile) != nil ) then
        carry.lerpAng = carry:GetAngles()
    end

    carry:Spawn()

    local physicsObject = carry:GetPhysicsObject()
    if ( IsValid(physicsObject) ) then
        physicsObject:SetMass(200)
        physicsObject:SetDamping(0, 1000)
        physicsObject:EnableGravity(false)
        physicsObject:EnableCollisions(false)
        physicsObject:EnableMotion(false)
        physicsObject:AddGameFlag(FVPHYSICS_PLAYER_HELD)
    end

    local bone = math.Clamp(traceData.PhysicsBone, 0, 1)
    if ( entity:GetClass() == "prop_ragdoll" ) then
        bone = traceData.PhysicsBone
        self.holdingBone = bone
        holdingPhysicsObject = entity:GetPhysicsObjectNum(bone)
    end

    holdingPhysicsObject:AddGameFlag(FVPHYSICS_PLAYER_HELD)

    local maxForce = MARAUTH_CONFIG_HANDS_MAX_FORCE
    local size = entity:OBBMaxs() - entity:OBBMins()
    local bBallSocket = entity:IsRagdoll() or math.max(size.x, size.y, size.z) > 60

    if ( !entity:IsRagdoll() and profile.constraint ) then
        bBallSocket = profile.constraint == "ballsocket"
    end

    if ( bBallSocket ) then
        self.axConstraint = constraint.Ballsocket(carry, entity, 0, bone, holdingPhysicsObject:WorldToLocal(pos), maxForce / 3, 0, 1)
    else
        self.axConstraint = constraint.Weld(carry, entity, 0, bone, maxForce, true)

        entity.HandsConstraint = self.axConstraint
    end

    if ( !IsValid(self.axConstraint) ) then
        self:Reset()
        return false
    end

    entity.oldCollisionGroup = entity.oldCollisionGroup or entity:GetCollisionGroup()
    entity:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)

    local children = entity:GetChildren()
    for i = 1, #children do
        children[i]:SetCollisionGroup(COLLISION_GROUP_PASSABLE_DOOR)
    end

    self:SetCarryTarget(entity)
    self.bCarryStarted = true

    hook.Run("HandsCarryStarted", self, client, entity)

    client:EmitSound("physics/body/body_medium_impact_soft" .. math.random(3) .. ".wav", 60)

    hook.Run("PlayerPickup", client, entity)

    return true
end
