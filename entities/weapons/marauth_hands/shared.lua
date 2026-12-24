--- Bare hands: the weapon every character carries. It carries physics props, throws what it is holding, knocks on doors, and punches once the fists are up.
--- Primary fire throws what you are carrying, punches with the fists raised, and otherwise picks up whatever you are looking at.
--- Secondary fire sets down what you are carrying, knocks on the door in front of you, shoves a player with the hands raised or lowered, and otherwise picks up whatever you are looking at.
--- The peaceful half of that map (carry, set down, throw, knock) works with the hands lowered, which is what `SWEP.FireWhenLowered` buys: the framework's lowered-fire block in `marauth.animation:BlockLoweredFire` skips this weapon entirely, so both mouse buttons still arrive while the hands hang at the character's side. Punching stays gated on `PLAYER:IsWeaponRaised`, which the reload-key hold toggles the same way it does for every other weapon.
---@realm shared

SWEP.PrintName = "#marauth.ent.marauth_hands.name"
SWEP.Author = "riggs9162"
SWEP.Category = "Marauth"
SWEP.Contact = ""
SWEP.Purpose = "#marauth.ent.marauth_hands.purpose"
SWEP.Instructions = "#marauth.ent.marauth_hands.instructions"

if ( CLIENT ) then
    marauth.language:AddEngine("marauth.ent.marauth_hands.name", "entities.marauth_hands.name")
    marauth.language:AddEngine("marauth.ent.marauth_hands.purpose", "entities.marauth_hands.purpose")
    marauth.language:AddEngine("marauth.ent.marauth_hands.instructions", "entities.marauth_hands.instructions")
end

SWEP.Slot = 0
SWEP.SlotPos = 0
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = true

SWEP.ViewModel = Model("models/weapons/c_arms.mdl")
SWEP.WorldModel = ""

SWEP.UseHands = true
SWEP.Spawnable = true

SWEP.ViewModelFOV = 45
SWEP.ViewModelFlip = false
SWEP.AnimPrefix = "rpg"

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = ""
SWEP.Primary.Damage = 5
SWEP.Primary.Delay = 0.5

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = 0
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = ""
SWEP.Secondary.Delay = 0.5

-- Third-person pose, picked by the raise state in `UpdateRaiseState`: empty hands while lowered, fists (which the animation service translates into the melee set) while raised.
SWEP.HoldType = "normal"
SWEP.RaisedHoldType = "fist"

-- Keeps both mouse buttons alive while the hands are lowered; see the file header. Without it the entire carry half of the weapon would be unreachable until the character put their fists up.
SWEP.FireWhenLowered = true

if ( SERVER ) then
    AddCSLuaFile("sh_carry.lua")
end

include("sh_carry.lua")

MARAUTH_PRIV_HANDS_PUNCH = MARAUTH_PRIV_HANDS_PUNCH or "hands.punch"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_HANDS_PUNCH, {
        name        = "@entities.hands.privilege.punch.name",
        description = "@entities.hands.privilege.punch.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = MARAUTH_USERGROUP_ID_ADMIN,
    })
end

-- Lowered view model offset. Gentler than the framework default, which is shaped for a weapon with a muzzle to dip rather than a pair of empty arms.
SWEP.LoweredViewModelPos = Vector(1, -3, -3)
SWEP.LoweredViewModelAng = Angle(-14, 8, 0)

-- Reach (units, pre-squared for the comparison) for knocking on a door, measured from the door's origin rather than the surface the trace hit.
local KNOCK_RANGE_SQR = 6000

-- Reach (units, pre-squared) for shoving a player.
local PUSH_RANGE_SQR = 2000

-- Delay (seconds) between the shove being thrown and it landing, so the target moves as the arms extend rather than the instant the button goes down.
local PUSH_IMPACT_DELAY = 0.25

-- Horizontal speed a shoved player is given.
local PUSH_FORCE = 359

-- Refire delays. Carrying is meant to feel immediate, so a grab or a set-down costs a fraction of what a swing does; a knock deliberately locks primary fire for longer so knocking never rolls into punching the door.
local PICKUP_DELAY = 0.2
local RAGDOLL_PICKUP_DELAY = 1
local THROW_DELAY = 0.4
local KNOCK_DELAY = 0.4
local KNOCK_PRIMARY_DELAY = 1

-- Hull the interaction trace sweeps, wide enough that a door or a player is hit without precise aim.
local INTERACT_MINS = Vector(-16, -16, -16)
local INTERACT_MAXS = Vector(16, 16, 16)

-- Hull the punch falls back to when the centre line misses, matching the stock fists: a swing that grazes an edge still connects.
local PUNCH_MINS = Vector(-10, -10, -8)
local PUNCH_MAXS = Vector(10, 10, 8)

local throwViewPunchAngle = Angle(2, 5, 0.125)
local knockViewPunchAngle = Angle(-1.3, 1.8, 0)
local punchViewPunchAngle = Angle(-1.3, -1.8, 0)
local entityViewPunchAngle = Angle(8, 0, 0)
local pushViewPunchAngle = Angle(1, 3, 0)

function SWEP:Precache()
    util.PrecacheModel(self.ViewModel)
    util.PrecacheModel(self.WorldModel)

    util.PrecacheSound("npc/vort/claw_swing1.wav")
    util.PrecacheSound("npc/vort/claw_swing2.wav")
    util.PrecacheSound("physics/plastic/plastic_box_impact_hard1.wav")
    util.PrecacheSound("physics/plastic/plastic_box_impact_hard2.wav")
    util.PrecacheSound("physics/plastic/plastic_box_impact_hard3.wav")
    util.PrecacheSound("physics/plastic/plastic_box_impact_hard4.wav")
    util.PrecacheSound("physics/wood/wood_crate_impact_hard2.wav")
    util.PrecacheSound("physics/wood/wood_crate_impact_hard3.wav")
end

--- Networks what the hands are carrying. Both realms route primary and secondary fire off this, so without it the client would predict a punch on the frame the server threw a crate.
---@realm shared
function SWEP:SetupDataTables()
    self:NetworkVar("Entity", 0, "CarryTarget")
end

--- Whether the hands are carrying something. The server answers from the carry rig it owns rather than from the networked copy, so a snapshot it has not sent yet can never talk it into throwing a punch with a crate in its hands; the client has only the networked copy to go on.
---@realm shared
---@return boolean bCarrying
function SWEP:IsCarrying()
    if ( SERVER ) then
        return IsValid(self:GetTable().axHoldingEntity)
    end

    return IsValid(self:GetCarryTarget())
end

function SWEP:Initialize()
    self:SetHoldType(self.HoldType)
end

function SWEP:Deploy()
    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    self:Reset()

    -- Cleared rather than stamped, so the first Think after the draw syncs the hold type to whatever the character is currently doing without playing a transition they never asked for.
    self.bRaised = nil

    return true
end

function SWEP:Holster()
    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    self:Reset()
    self.bRaised = nil

    return true
end

function SWEP:OnRemove()
    self:Reset()
end

function SWEP:Reload()
    return false
end

-- ---------------------------------------------------------------------------
-- Raise state
-- ---------------------------------------------------------------------------

--- Plays the first sequence of `...` the view model actually has. c_arms ships the fists set, but the model is routinely replaced by playermodel and animation packs, and feeding the `-1` from a failed `LookupSequence` straight into `SendViewModelMatchingSequence` snaps the arms to whatever sequence 0 happens to be.
---@realm shared
---@param ... string Candidate sequence names, best first.
---@return boolean bPlayed True when one of the candidates existed and was sent.
function SWEP:PlayViewModelSequence(...)
    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return false end

    local viewModel = owner:GetViewModel()
    if ( !IsValid(viewModel) ) then return false end

    local names = {...}
    for i = 1, #names do
        local sequence = viewModel:LookupSequence(names[i])
        if ( sequence != -1 ) then
            viewModel:SendViewModelMatchingSequence(sequence)

            return true
        end
    end

    return false
end

--- Brings the weapon in step with the owner's raise state: the hold type swaps the third-person pose between empty hands and fists, and the view model plays the matching draw or holster. Polled from `Think` on both realms instead of hanging off `OnWeaponRaisedChanged`, because that hook only fires server-side while the view model half of the transition belongs to the owning client.
---@realm shared
function SWEP:UpdateRaiseState()
    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    local bRaised = owner:IsWeaponRaised()
    if ( self.bRaised == bRaised ) then return end

    local bDeployed = ( self.bRaised != nil )
    self.bRaised = bRaised

    self:SetHoldType(bRaised and self.RaisedHoldType or self.HoldType)

    if ( !bDeployed ) then return end

    if ( bRaised ) then
        self:PlayViewModelSequence("fists_draw")
    else
        self:PlayViewModelSequence("fists_holster", "fists_idle_01", "idle")
    end
end

-- ---------------------------------------------------------------------------
-- Carry state
-- ---------------------------------------------------------------------------

local function SetSubPhysMotionEnabled(entity, enable)
    if ( !IsValid(entity) ) then return end

    for i = 0, entity:GetPhysicsObjectCount() - 1 do
        local subphys = entity:GetPhysicsObjectNum(i)

        if ( IsValid(subphys) ) then
            subphys:EnableMotion(enable)

            if ( enable ) then
                subphys:Wake()
            end
        end
    end
end

local function VelocityRemove(entity, normalize)
    if ( normalize ) then
        local physicsObject = entity:GetPhysicsObject()
        if ( IsValid(physicsObject) ) then
            physicsObject:SetVelocity(vector_origin)
        end

        entity:SetVelocity(vector_origin)

        SetSubPhysMotionEnabled(entity, false)
        timer.Simple(0, function() SetSubPhysMotionEnabled(entity, true) end)
    else
        local physicsObject = entity:GetPhysicsObject()
        local vel = IsValid(physicsObject) and physicsObject:GetVelocity() or entity:GetVelocity()
        local len = math.min(MARAUTH_CONFIG_HANDS_DROP_VELOCITY_MAX, vel:Length2D())

        vel:Normalize()
        vel = vel * len

        SetSubPhysMotionEnabled(entity, false)

        timer.Simple(0, function()
            if ( !IsValid(entity) ) then return end

            SetSubPhysMotionEnabled(entity, true)

            if ( IsValid(physicsObject) ) then
                physicsObject:SetVelocity(vel)
            end

            entity:SetVelocity(vel)
            entity:SetLocalAngularVelocity(angle_zero)
        end)
    end
end

local function VelocityThrow(entity, owner, power)
    local physicsObject = entity:GetPhysicsObject()
    local vel = owner:GetAimVector()
    vel = vel * power

    local len = math.min(MARAUTH_CONFIG_HANDS_THROW_VELOCITY_MAX, vel:Length2D())
    vel:Normalize()
    vel = vel * len

    SetSubPhysMotionEnabled(entity, false)

    timer.Simple(0, function()
        if ( IsValid(entity) ) then
            SetSubPhysMotionEnabled(entity, true)

            if ( IsValid(physicsObject) ) then
                physicsObject:SetVelocity(vel)
            end

            entity:SetVelocity(vel)
            entity:SetLocalAngularVelocity(angle_zero)
        end
    end)
end

--- Tears the carry rig down and hands the entity back to the physics engine, either set down in place or launched along the owner's aim. Server state only, so the client half is a no-op: the networked carry target is what the client reads.
---@realm server
---@param bThrow? boolean True to launch the entity instead of setting it down.
function SWEP:Reset(bThrow)
    if ( CLIENT ) then return end

    local selfTable = self:GetTable()
    local entity = selfTable.axHoldingEntity
    local bCarryStarted = selfTable.bCarryStarted
    local attachedCarry = selfTable.axAttachedCarry

    selfTable.bCarryStarted = nil
    SafeRemoveEntity(selfTable.axCarry)
    SafeRemoveEntity(selfTable.axConstraint)

    if ( IsValid(selfTable.axHoldingEntity) ) then
        if ( attachedCarry ) then
            self:DetachAttachedCarry(entity, attachedCarry)
        end

        local desiredCollisionGroup = selfTable.axHoldingEntity.oldCollisionGroup or COLLISION_GROUP_NONE
        selfTable.axHoldingEntity:SetCollisionGroup(desiredCollisionGroup)
        selfTable.axHoldingEntity.oldCollisionGroup = nil

        local children = selfTable.axHoldingEntity:GetChildren()
        if ( !attachedCarry ) then
            for i = 1, #children do
                children[i]:SetCollisionGroup(desiredCollisionGroup)
            end
        end

        local physicsObject = selfTable.axHoldingEntity:GetPhysicsObject()
        if ( selfTable.holdingBone ) then
            physicsObject = selfTable.axHoldingEntity:GetPhysicsObjectNum(selfTable.holdingBone)
            selfTable.holdingBone = nil
        end

        if ( IsValid(physicsObject) ) then
            physicsObject:ClearGameFlag(FVPHYSICS_PLAYER_HELD)
            physicsObject:AddGameFlag(FVPHYSICS_WAS_THROWN)
            physicsObject:EnableCollisions(!attachedCarry or attachedCarry.bCollisions)
            physicsObject:EnableGravity(!attachedCarry or attachedCarry.bGravity)
            physicsObject:EnableDrag(!attachedCarry or attachedCarry.bDrag)
            physicsObject:EnableMotion(true)
        end

        if ( !bThrow ) then
            VelocityRemove(selfTable.axHoldingEntity)
        else
            VelocityThrow(selfTable.axHoldingEntity, self:GetOwner(), 300)
        end
    end

    selfTable.axHoldingEntity = nil
    selfTable.axCarry = nil
    selfTable.axConstraint = nil
    selfTable.axAttachedCarry = nil
    selfTable.holdingBone = nil

    self:SetCarryTarget(NULL)

    if ( bCarryStarted and IsValid(entity) ) then
        hook.Run("HandsCarryEnded", self, self:GetOwner(), entity, bThrow == true)
    end
end

--- Releases the old carry rig before refreshed weapon definitions can replace its callbacks.
function SWEP:OnReloaded()
    self:Reset()
end

--- Releases the carried entity, set down or thrown, and fires the drop hooks. Server-side; the shared callers own the animation and the sound that sell it.
---@realm server
---@param bThrow? boolean True to launch the entity along the owner's aim.
function SWEP:Drop(bThrow)
    if ( CLIENT ) then return end
    if ( !self:CheckValidity() ) then return end
    if ( !self:AllowEntityDrop() ) then return end

    local selfTable = self:GetTable()
    local owner = self:GetOwner()
    local entity = selfTable.axHoldingEntity

    if ( hook.Run("PlayerCanDropEntity", owner, entity, bThrow or false) == false ) then
        return
    end

    entity:SetPhysicsAttacker(owner)

    self:Reset(bThrow)

    local physicsObject = entity:GetPhysicsObject()

    if ( IsValid(physicsObject) ) then
        physicsObject:Wake()
    end

    hook.Run("PlayerDropEntity", owner, entity, bThrow or false)
end

--- Validates a physical rig or attached carry, resetting it when ownership or its required entities stop being valid.
---@realm server
---@return boolean bValid
function SWEP:CheckValidity()
    local selfTable = self:GetTable()

    if ( selfTable.axAttachedCarry ) then
        if ( self:IsAttachedCarryValid() ) then return true end

        self:Reset()
        return false
    end

    if ( !IsValid(selfTable.axHoldingEntity) or !IsValid(selfTable.axCarry) or !IsValid(selfTable.axConstraint) ) then
        if ( selfTable.axHoldingEntity or selfTable.axCarry or selfTable.axConstraint ) then
            self:Reset()
        end

        return false
    end

    return true
end

--- Whether any player is currently standing on `entity`. Carrying something out from under a player is how you launch them across the map, so it bars a pickup and breaks an existing one.
---@realm shared
---@param entity Entity Entity to test.
---@return boolean bStoodOn
function SWEP:IsEntityStoodOn(entity)
    for _, client in player.Iterator() do
        if ( client:GetGroundEntity() == entity ) then
            return true
        end
    end

    return false
end

local down = Vector(0, 0, -1)

--- Whether the carried entity may be released right now. Blocks the release while the owner is airborne and holding the entity below themselves, which is what would otherwise let a player ride a crate upwards by dropping it under their own feet.
---@realm server
---@return boolean bAllowed
function SWEP:AllowEntityDrop()
    local owner = self:GetOwner()
    local selfTable = self:GetTable()
    local entity = selfTable.axAttachedCarry and selfTable.axHoldingEntity or selfTable.axCarry
    if ( !marauth.util:IsValidPlayer(owner) or !IsValid(entity) ) then return false end

    local ground = owner:GetGroundEntity()
    if ( ground and ( ground:IsWorld() or IsValid(ground) ) ) then return true end

    local diff = ( entity:GetPos() - owner:GetShootPos() ):GetNormalized()

    return down:Dot(diff) <= 0.75
end

-- ---------------------------------------------------------------------------
-- Targeting
-- ---------------------------------------------------------------------------

--- Hull trace along the owner's aim, used by every branch that asks what is in front of the character (knocking, shoving). Wider than an eye trace so a door or a player is hit without precise aim.
---@realm shared
---@return table traceData
function SWEP:TraceInteract()
    local owner = self:GetOwner()
    local start = owner:GetShootPos()

    return util.TraceHull({
        start = start,
        endpos = start + owner:GetAimVector() * MARAUTH_CONFIG_HANDS_RANGE_MAX,
        mask = MASK_SHOT,
        filter = {self, owner},
        mins = INTERACT_MINS,
        maxs = INTERACT_MAXS
    })
end

--- Punch trace: a centre line first, falling back to a hull when it misses, so a swing aimed at the edge of a target still lands. Mirrors how the stock fists trace.
---@realm shared
---@return table traceData
function SWEP:TracePunch()
    local owner = self:GetOwner()
    local start = owner:GetShootPos()
    local endpos = start + owner:GetAimVector() * MARAUTH_CONFIG_HANDS_RANGE_MAX

    local traceData = util.TraceLine({
        start = start,
        endpos = endpos,
        mask = MASK_SHOT,
        filter = owner
    })

    if ( IsValid(traceData.Entity) ) then return traceData end

    local hullData = util.TraceHull({
        start = start,
        endpos = endpos,
        mask = MASK_SHOT,
        filter = owner,
        mins = PUNCH_MINS,
        maxs = PUNCH_MAXS
    })

    if ( IsValid(hullData.Entity) ) then return hullData end

    return traceData
end

--- Whether `entity` is a door, and so a knock target rather than something to hit.
---@realm shared
---@param entity Entity Entity to test.
---@return boolean bDoor
function SWEP:IsDoor(entity)
    return string.find(entity:GetClass(), "door") != nil
end

--- Reach (units) at which `target` can be grabbed. Ragdolls are held closer than props so a body cannot be lifted out of a doorway from across the room.
---@realm shared
---@param target Entity Entity being grabbed.
---@return number range
function SWEP:GetRange(target)
    local customRange = hook.Run("GetPickupRange", self, target)
    if ( customRange ) then
        return customRange
    end

    if ( IsValid(target) and target:IsRagdoll() ) then
        return 96
    end

    return 128
end

--- Whether `target` is eligible to be picked up at all: it needs a movable physics object under the mass cap, nobody standing on it, and the blessing of `PlayerCanPickup`. Players and NPCs are never eligible however light they are; a body has to be a ragdoll before anyone can carry it.
---@realm shared
---@param target Entity Entity being grabbed.
---@return boolean bAllowed
function SWEP:AllowPickup(target)
    if ( !IsValid(target) or target:IsPlayer() or target:IsNPC() ) then return false end

    local physicsObject = target:GetPhysicsObject()
    local owner = self:GetOwner()

    return ( IsValid(physicsObject)
    and marauth.util:IsValidPlayer(owner)
    and !physicsObject:HasGameFlag(FVPHYSICS_NO_PLAYER_PICKUP)
    and physicsObject:GetMass() < MARAUTH_CONFIG_HANDS_CARRY_MASS_MAX
    and !self:IsEntityStoodOn(target)
    and target.CanPickup != false )
    and hook.Run("PlayerCanPickup", owner, target) != false
end

-- ---------------------------------------------------------------------------
-- Attacks
-- ---------------------------------------------------------------------------

function SWEP:PrimaryAttack()
    if ( !IsFirstTimePredicted() ) then return end

    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    if ( self:IsCarrying() ) then
        self:DoThrow()

        return
    end

    if ( owner:IsWeaponRaised() ) then
        self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
        self:DoPunch()

        return
    end

    self:DoPickup()
end

function SWEP:SecondaryAttack()
    if ( !IsFirstTimePredicted() ) then return end

    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end

    if ( self:IsCarrying() ) then
        self:SetNextSecondaryFire(CurTime() + self.Secondary.Delay)
        self:Drop(false)

        return
    end

    local entity = self:TraceInteract().Entity
    if ( IsValid(entity) ) then
        if ( self:IsDoor(entity) ) then
            self:DoKnock(entity)

            return
        end

        if ( marauth.util:IsValidPlayer(entity) and entity:Alive() ) then
            self:DoPush(entity)

            return
        end
    end

    self:DoPickup()
end

--- Returns the shared refire delay after a successful ordinary or external pickup.
---@realm shared
---@param target Entity
---@return number
function SWEP:GetPickupDelay(target)
    return target:IsRagdoll() and RAGDOLL_PICKUP_DELAY or PICKUP_DELAY
end

--- Grabs whatever the owner is looking at. Runs on both realms so the reach animation lands the moment the button goes down; the carry rig itself is built server-side by `SWEP:Pickup`.
---@realm shared
---@return boolean bPickedUp True when the target passed every gate and the grab was attempted.
function SWEP:DoPickup()
    local owner = self:GetOwner()

    self:SetNextPrimaryFire(CurTime() + PICKUP_DELAY)
    self:SetNextSecondaryFire(CurTime() + PICKUP_DELAY)

    local traceData = owner:GetEyeTrace(MASK_SHOT)
    local entity = traceData.Entity

    if ( !self:CanPickupTarget(entity, traceData.HitPos) ) then return false end

    local delay = self:GetPickupDelay(entity)
    self:SetNextPrimaryFire(CurTime() + delay)
    self:SetNextSecondaryFire(CurTime() + delay)

    if ( SERVER ) then
        return self:Pickup(traceData)
    end

    return true
end

--- Launches the carried entity along the owner's aim.
---@realm shared
function SWEP:DoThrow()
    local owner = self:GetOwner()

    self:SetNextPrimaryFire(CurTime() + THROW_DELAY)
    self:SetNextSecondaryFire(CurTime() + THROW_DELAY)

    owner:SetAnimation(PLAYER_ATTACK1)
    owner:ViewPunch(throwViewPunchAngle)

    if ( CLIENT ) then return end

    owner:EmitSound("npc/vort/claw_swing" .. math.random(2) .. ".wav", 60)

    self:Drop(true)
end

--- Knocks on a door. Deliberately reachable with the hands lowered: announcing yourself at someone's door is not an act of violence, and having to put your fists up first reads as one.
---@realm shared
---@param door Entity Door being knocked on.
function SWEP:DoKnock(door)
    local owner = self:GetOwner()

    self:SetNextPrimaryFire(CurTime() + KNOCK_PRIMARY_DELAY)
    self:SetNextSecondaryFire(CurTime() + KNOCK_DELAY)

    if ( door:GetPos():DistToSqr(owner:GetPos()) > KNOCK_RANGE_SQR ) then return end
    if ( hook.Run("PlayerCanKnock", owner, door) == false ) then return end

    owner:SetAnimation(PLAYER_ATTACK1)
    owner:ViewPunch(knockViewPunchAngle)

    if ( CLIENT ) then return end

    owner:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav", 60)

    hook.Run("PlayerKnock", owner, door)
end

--- Shoves a player away. Gated on raised fists like the punch is: it is a hostile act, and it should cost the character the same visible tell.
---@realm shared
---@param target Player Player being shoved.
function SWEP:DoPush(target)
    local owner = self:GetOwner()

    self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
    self:SetNextSecondaryFire(CurTime() + self.Secondary.Delay)

    if ( target:GetPos():DistToSqr(owner:GetPos()) > PUSH_RANGE_SQR ) then return end
    if ( hook.Run("PlayerCanPush", owner, target) == false ) then return end

    owner:SetAnimation(PLAYER_ATTACK1)
    owner:ViewPunch(pushViewPunchAngle)

    if ( CLIENT ) then return end

    owner:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(2, 5) .. ".wav", 60)

    timer.Simple(PUSH_IMPACT_DELAY, function()
        if ( !IsValid(owner) or !IsValid(target) ) then return end

        local direction = owner:GetAimVector() * PUSH_FORCE
        direction.z = 0

        target:SetVelocity(direction)
        target:ViewPunch(Angle(math.random(2), math.random(2, 6), math.random(-3, 0)))
        target:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(2, 5) .. ".wav", 60)
    end)

    hook.Run("PlayerPush", owner, target)
end

--- Throws a punch. Only reachable with the fists raised, so a character reaching for a crate can never swing at the person standing behind it.
---@realm shared
function SWEP:DoPunch()
    local owner = self:GetOwner()
    if ( !marauth.util:IsValidPlayer(owner) ) then return end
    if ( !owner:HasPrivilege(MARAUTH_PRIV_HANDS_PUNCH) ) then return end

    if ( SERVER ) then
        owner:LagCompensation(true)
    end

    local traceData = self:TracePunch()

    if ( SERVER ) then
        owner:LagCompensation(false)
    end

    if ( hook.Run("PrePlayerPunch", owner, traceData) == false ) then return end

    owner:SetAnimation(PLAYER_ATTACK1)
    self:EmitSound(Sound("WeaponFrag.Throw"))

    local bLeft = ( math.random(2) == 1 )
    owner:ViewPunch(bLeft and punchViewPunchAngle or knockViewPunchAngle)
    self:PlayViewModelSequence(bLeft and "fists_left" or "fists_right")

    if ( SERVER and traceData.Hit ) then
        self:ApplyPunch(owner, traceData)
    end

    hook.Run("PostPlayerPunch", owner, traceData)
end

--- Resolves what a landed punch did to whatever it hit: damage and a shove for a player, damage plus a physics impulse (and the odd bruised knuckle) for anything else, a wall slap for the world.
---@realm server
---@param owner Player Player who threw the punch.
---@param traceData table Trace the punch landed on.
function SWEP:ApplyPunch(owner, traceData)
    local entity = traceData.Entity
    if ( !IsValid(entity) ) then
        if ( !traceData.HitWorld ) then return end

        owner:EmitSound(Sound("Flesh.ImpactHard"))
        hook.Run("OnPlayerPunchHitWorld", owner, traceData)

        return
    end

    hook.Run("OnPlayerPunch", owner, traceData)

    local damageInfo = DamageInfo()
    damageInfo:SetAttacker(owner)
    damageInfo:SetInflictor(self)
    damageInfo:SetDamage(math.Rand(self.Primary.Damage * 0.8, self.Primary.Damage * 1.2))
    damageInfo:SetDamageType(DMG_CLUB)
    damageInfo:SetDamagePosition(traceData.HitPos)
    damageInfo:SetDamageForce(owner:GetAimVector() * 1000)
    damageInfo:SetReportedPosition(owner:GetShootPos())

    if ( hook.Run("PlayerPunchDamage", owner, entity, damageInfo, traceData) == false ) then return end

    owner:EmitSound(Sound("Flesh.ImpactHard"))
    entity:DispatchTraceAttack(damageInfo, traceData, traceData.HitNormal)

    if ( marauth.util:IsValidPlayer(entity) ) then
        local pushback = owner:GetAimVector() * 100
        pushback.z = 50

        entity:SetVelocity(entity:GetVelocity() + pushback)

        hook.Run("OnPlayerPunchHitPlayer", owner, entity, traceData)

        return
    end

    if ( math.random(2) == 1 ) then
        entity:EmitSound("physics/plastic/plastic_box_impact_hard" .. math.random(4) .. ".wav", 80)
    else
        entity:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav", 80)
    end

    local physicsObject = entity:GetPhysicsObject()
    if ( IsValid(physicsObject) and physicsObject:IsMoveable() and !physicsObject:HasGameFlag(FVPHYSICS_PLAYER_HELD) ) then
        local mass = physicsObject:GetMass()
        physicsObject:ApplyForceOffset(owner:GetAimVector() * math.random(64, 256) * mass, traceData.HitPos)

        -- Punching something heavy hurts: the heavier it is, the likelier the swing costs the character a little health instead of moving it.
        if ( math.random(0, mass / 10) > mass / 11 ) then
            owner:TakeDamage(5, owner, self)
            owner:ViewPunch(entityViewPunchAngle)
        end
    end

    hook.Run("OnPlayerPunchHitEntity", owner, entity, traceData)
end
