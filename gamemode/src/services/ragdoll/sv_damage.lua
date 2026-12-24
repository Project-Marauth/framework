---@class marauth.ragdoll
--- Damage to living bodies. The engine hurts a ragdoll once for every physics bone that strikes something, which forwarded to the owner let a knocked-down player die to their own limbs hitting the floor. A living body instead takes a hard landing as a fall, measured from the body as a whole and judged once by the fall damage service, and a moving object striking it only for its hardest hit.
marauth.ragdoll = marauth.ragdoll or {}

-- Speed, in units per second, below which something a body touches counts as standing still. Striking it is the body's own landing; anything faster is a strike on the body.
local STATIC_PARTNER_SPEED = 100

-- Units traced either side of a hit on a body to find the bone it struck.
local HIT_TRACE_LENGTH = 16

--- Returns the mass-weighted velocity of a body's physics bones: how fast the body as a whole is travelling, which a flailing limb barely changes.
---@realm server
---@param body Entity
---@param out? Vector Vector to write the result into instead of a new one.
---@return Vector velocity
function marauth.ragdoll:GetBodyVelocity(body, out)
    local x, y, z, mass = 0, 0, 0, 0

    for i = 0, body:GetPhysicsObjectCount() - 1 do
        local physObj = body:GetPhysicsObjectNum(i)
        if ( !IsValid(physObj) ) then continue end

        local boneMass = physObj:GetMass()
        local boneVelocity = physObj:GetVelocity()
        x = x + boneVelocity.x * boneMass
        y = y + boneVelocity.y * boneMass
        z = z + boneVelocity.z * boneMass
        mass = mass + boneMass
    end

    if ( mass > 0 ) then x, y, z = x / mass, y / mass, z / mass end

    out = out or Vector()
    out:SetUnpacked(x, y, z)

    return out
end

--- Returns whether something a body touched was standing still: the world, anything frozen, or anything slower than `STATIC_PARTNER_SPEED`. Touching one is the body's own landing rather than a strike.
---@realm server
---@param entity Entity
---@param velocity? Vector Its velocity before the touch. Defaults to its current velocity.
---@return boolean bStatic
function marauth.ragdoll:IsStaticImpactPartner(entity, velocity)
    if ( !IsValid(entity) or entity:IsWorld() ) then return true end

    local physObj = entity:GetPhysicsObject()
    if ( IsValid(physObj) and !physObj:IsMotionEnabled() ) then return true end

    velocity = velocity or ( IsValid(physObj) and physObj:GetVelocity() or entity:GetVelocity() )

    return velocity:Length() < STATIC_PARTNER_SPEED
end

--- Returns the open impact window for one source of impacts on a body, opening a fresh one of `MARAUTH_CONFIG_RAGDOLL_IMPACT_WINDOW` seconds when the last has run out.
---@realm server
---@param entry table The body's attachment.
---@param key any `"landing"`, or the entity striking the body.
---@return table window `{ expires, dealt, bAbsorbed }`
function marauth.ragdoll:GetImpactWindow(entry, key)
    entry.impacts = entry.impacts or {}

    local now = CurTime()
    local window = entry.impacts[key]
    if ( window and now < window.expires ) then return window end

    window = {
        expires = now + MARAUTH_CONFIG_RAGDOLL_IMPACT_WINDOW,
        dealt = 0,
    }
    entry.impacts[key] = window

    return window
end

--- Returns how far a hit exceeds the hardest one already dealt in its window, and records it as the new hardest. A window that absorbed its first hit deals nothing at all.
---@realm server
---@param window table
---@param damage number
---@return number excess
function marauth.ragdoll:TakeImpactExcess(window, damage)
    if ( window.bAbsorbed ) then return 0 end

    local excess = damage - window.dealt
    if ( excess <= 0 ) then return 0 end

    window.dealt = damage

    return excess
end

--- Starts judging the impacts of a freshly attached body: seeds its travelling velocity from the pose it was built with and listens for every bone touching anything.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:WatchImpacts(client, entry)
    entry.velocity = self:GetBodyVelocity(entry.body)
    entry.touchTimes = {}
    entry.touchStatic = {}

    entry.body:AddCallback("PhysicsCollide", function(body, data)
        marauth.ragdoll:OnBodyCollide(client, entry, data)
    end)
end

--- Samples how fast every living body is travelling, once a tick and so always from before the physics step its impacts happen in.
---@realm server
function marauth.ragdoll:SampleBodyVelocities()
    for _, entry in pairs(self.active) do
        if ( entry.velocity and IsValid(entry.body) ) then self:GetBodyVelocity(entry.body, entry.velocity) end
    end
end

--- Records one bone of a living body touching something other than itself. Whether the other side was standing still is kept for the engine's damage from the same touch; a touch of something standing still is a landing, at the speed the body as a whole was travelling into the surface, and the hardest harmful landing of a tick is dealt on the next one, since nothing may be dealt from inside the physics step.
---@realm server
---@param client Player
---@param entry table
---@param data table CollisionData of the touch.
function marauth.ragdoll:OnBodyCollide(client, entry, data)
    if ( !IsValid(client) or self.active[client:SteamID64()] != entry ) then return end

    local partner = data.HitEntity
    if ( partner == nil or partner == entry.body ) then return end

    local bStatic = self:IsStaticImpactPartner(partner, data.TheirOldVelocity)
    entry.touchTimes[partner] = CurTime()
    entry.touchStatic[partner] = bStatic

    if ( !bStatic ) then return end

    local approach = data.OurOldVelocity:Dot(data.HitNormal)
    local direction = approach < 0 and -1 or 1
    local speed = math.min(math.abs(approach), entry.velocity:Dot(data.HitNormal) * direction)
    if ( speed <= ( entry.landingSpeed or 0 ) or marauth.falldamage:GetDamageForSpeed(speed) <= 0 ) then return end

    entry.landingSpeed = speed
    entry.landingPosition = data.HitPos

    if ( entry.bLandingQueued ) then return end

    entry.bLandingQueued = true

    timer.Simple(0, function()
        marauth.ragdoll:DealLanding(client, entry)
    end)
end

--- Deals the hardest landing a living body made last tick as a fall. Nothing is dealt while a player holds the body; otherwise the fall damage service judges it at the body's speed into the surface, with its cushions, protection, `ShouldTakeFallDamage` and area and surface scales. A landing judged harmless absorbs its whole window. The owning system sees the damage first through `PlayerRagdollTakeDamage`.
---@realm server
---@param client Player
---@param entry table
function marauth.ragdoll:DealLanding(client, entry)
    local speed, position = entry.landingSpeed, entry.landingPosition
    entry.bLandingQueued, entry.landingSpeed, entry.landingPosition = nil, nil, nil

    if ( !IsValid(client) or self.active[client:SteamID64()] != entry ) then return end
    if ( !IsValid(entry.body) or entry.body:IsPlayerHolding() ) then return end

    local window = self:GetImpactWindow(entry, "landing")
    if ( window.bAbsorbed ) then return end

    local damage = marauth.falldamage:JudgeLanding(client, speed, position)
    if ( damage <= 0 ) then
        window.bAbsorbed = true
        return
    end

    damage = self:TakeImpactExcess(window, damage)
    if ( damage <= 0 ) then return end

    local world = game.GetWorld()
    local dmginfo = DamageInfo()
    dmginfo:SetDamage(damage)
    dmginfo:SetDamageType(DMG_FALL)
    dmginfo:SetAttacker(world)
    dmginfo:SetInflictor(world)
    dmginfo:SetDamagePosition(position)

    if ( hook.Run("PlayerRagdollTakeDamage", client, entry.body, dmginfo, entry.reason) != nil ) then return end

    marauth.falldamage:Apply(client, dmginfo:GetDamage(), speed)
end

--- Narrows the engine's impact damage on a living body, dealt once for every bone that touched, down to what the body should feel. Touching something standing still deals nothing here, since `DealLanding` takes it as a fall; a moving object striking the body deals only how far its hit exceeds its hardest one inside the impact window. Whether the striker was moving is taken from the touch itself when one was recorded this tick.
---@realm server
---@param entry table
---@param dmginfo CTakeDamageInfo Engine impact damage, `DMG_CRUSH`.
---@return boolean bRemaining False when nothing is left to deal.
function marauth.ragdoll:FilterImpactDamage(entry, dmginfo)
    local inflictor = dmginfo:GetInflictor()
    local touched = entry.touchTimes and entry.touchTimes[inflictor]

    local bStatic

    if ( touched and touched >= CurTime() - engine.TickInterval() ) then
        bStatic = entry.touchStatic[inflictor]
    else
        bStatic = self:IsStaticImpactPartner(inflictor)
    end

    if ( bStatic ) then return false end

    local damage = self:TakeImpactExcess(self:GetImpactWindow(entry, inflictor), dmginfo:GetDamage())
    if ( damage <= 0 ) then return false end

    dmginfo:SetDamage(damage)

    return true
end

--- Cushions the next hard landing of a living body a player lets go of with the physics gun, for `MARAUTH_CONFIG_RAGDOLL_DROP_CUSHION` seconds.
---@realm server
---@param entity Entity
function marauth.ragdoll:HandleBodyDrop(entity)
    local client = self:GetOwner(entity)
    if ( !IsValid(client) or self:GetBody(client) != entity ) then return end

    marauth.falldamage:Cushion(client, MARAUTH_CONFIG_RAGDOLL_DROP_CUSHION)
end

--- Returns the bone a hit on a body struck. The hit is traced back along its force against the body alone, which names the physics bone it struck; failing that it is the physics bone nearest the damage position.
---@realm server
---@param body Entity
---@param dmginfo CTakeDamageInfo
---@return number|nil bone
function marauth.ragdoll:GetDamageBone(body, dmginfo)
    local position = dmginfo:GetDamagePosition()
    local direction = dmginfo:GetDamageForce():GetNormalized()

    if ( !direction:IsZero() ) then
        local trace = util.TraceLine({
            start = position - direction * HIT_TRACE_LENGTH,
            endpos = position + direction * HIT_TRACE_LENGTH,
            filter = function(entity) return entity == body end,
            mask = MASK_SHOT,
            ignoreworld = true,
        })

        local bone = trace.Entity == body and body:TranslatePhysBoneToBone(trace.PhysicsBone) or nil
        if ( isnumber(bone) and bone >= 0 ) then return bone end
    end

    local _, physBone = self:GetClosestPhysicsObject(body, position)
    if ( !physBone ) then return nil end

    local bone = body:TranslatePhysBoneToBone(physBone)
    if ( isnumber(bone) and bone >= 0 ) then return bone end
end

--- Returns the hitgroup of the hitbox on a bone, walking up the skeleton to the nearest bone that has one, or `HITGROUP_GENERIC` when none does.
---@realm server
---@param body Entity
---@param bone? number
---@return number hitgroup
function marauth.ragdoll:GetBoneHitGroup(body, bone)
    local set = body:GetHitboxSet()
    if ( !set ) then return HITGROUP_GENERIC end

    local count = body:GetHitBoxCount(set) or 0

    while ( isnumber(bone) and bone >= 0 ) do
        for i = 0, count - 1 do
            if ( body:GetHitBoxBone(i, set) == bone ) then return body:GetHitBoxHitGroup(i, set) end
        end

        bone = body:GetBoneParent(bone)
    end

    return HITGROUP_GENERIC
end

--- Scales a bullet hitting a living body the way it would scale hitting the standing player: `ScalePlayerDamage` runs with the hitgroup the bullet struck, so apparel protection, headshots and limb shots count the same lying down. Returns true when a listener blocked the damage.
---@realm server
---@param client Player
---@param body Entity
---@param dmginfo CTakeDamageInfo
---@return boolean bBlocked
function marauth.ragdoll:ScaleBulletDamage(client, body, dmginfo)
    local hitgroup = self:GetBoneHitGroup(body, self:GetDamageBone(body, dmginfo))

    return hook.Run("ScalePlayerDamage", client, hitgroup, dmginfo) == true
end
