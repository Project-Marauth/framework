--- Attaches a validated prop without applying an animated transform to a live physics constraint.
---@realm server
---@param entity Entity
---@param attachmentName string
---@return boolean
function SWEP:PickupAttachedEntity(entity, attachmentName)
    local owner = self:GetOwner()

    if ( !marauth.util:IsValidPlayer(owner) or !IsValid(entity) or owner:GetActiveWeapon() != self ) then return false end

    local physics = entity:GetPhysicsObject()
    local attachment = owner:LookupAttachment(attachmentName)

    if ( entity:IsRagdoll() or IsValid(entity:GetParent()) or constraint.HasConstraints(entity)
        or !IsValid(physics) or attachment <= 0 or attachment > 255
        or !owner:GetCharacter() or !owner:GetAttachment(attachment) ) then
        return false
    end

    self.axAttachedCarry = {
        owner = owner,
        character = owner:GetCharacter(),
        model = owner:GetModel(),
        attachment = attachment,
        moveType = entity:GetMoveType(),
        solid = entity:GetSolid(),
        bGravity = physics:IsGravityEnabled(),
        bDrag = physics:IsDragEnabled(),
        bCollisions = physics:IsCollisionEnabled(),
        bParentAnimates = entity:IsEffectActive(EF_PARENT_ANIMATES),
    }

    self.axHoldingEntity = entity
    entity.oldCollisionGroup = entity:GetCollisionGroup()
    physics:SetVelocity(vector_origin)
    physics:AddAngleVelocity(-physics:GetAngleVelocity())
    physics:EnableMotion(false)
    physics:EnableCollisions(false)
    physics:EnableGravity(false)
    physics:AddGameFlag(FVPHYSICS_PLAYER_HELD)
    entity:SetSolid(SOLID_NONE)
    entity:SetMoveType(MOVETYPE_NONE)
    entity:AddEffects(EF_PARENT_ANIMATES)
    entity:SetParent(owner, attachment)
    entity:SetLocalPos(vector_origin)
    entity:SetLocalAngles(angle_zero)
    self:SetCarryTarget(entity)
    self.bCarryStarted = true

    hook.Run("HandsCarryStarted", self, owner, entity)
    owner:EmitSound("physics/body/body_medium_impact_soft" .. math.random(3) .. ".wav", 60)
    hook.Run("PlayerPickup", owner, entity)

    return true
end

--- Rejects detached attachments and stale owners, characters or model attachment indices.
---@realm server
---@return boolean
function SWEP:IsAttachedCarryValid()
    local context = self.axAttachedCarry
    local entity = self.axHoldingEntity
    local owner = self:GetOwner()

    return context != nil and IsValid(entity) and IsValid(entity:GetPhysicsObject())
        and marauth.util:IsValidPlayer(owner) and owner == context.owner and owner:Alive()
        and owner:GetActiveWeapon() == self and owner:GetCharacter() == context.character
        and owner:GetModel() == context.model and entity:GetParent() == owner
        and entity:GetParentAttachment() == context.attachment
end

--- Lifts a release out of shallow floor penetration using the rotated collision bounds.
---@realm server
---@param entity Entity
---@param position Vector
---@param angles Angle
---@return Vector
function SWEP:GetAttachedReleasePosition(entity, position, angles)
    local boundsMin, boundsMax = entity:OBBMins(), entity:OBBMaxs()
    local mins = Vector(math.huge, math.huge, math.huge)
    local maxs = -mins

    for _, x in ipairs({boundsMin.x, boundsMax.x}) do
        for _, y in ipairs({boundsMin.y, boundsMax.y}) do
            for _, z in ipairs({boundsMin.z, boundsMax.z}) do
                local corner = LocalToWorld(Vector(x, y, z), angle_zero, vector_origin, angles)
                mins = Vector(math.min(mins.x, corner.x), math.min(mins.y, corner.y), math.min(mins.z, corner.z))
                maxs = Vector(math.max(maxs.x, corner.x), math.max(maxs.y, corner.y), math.max(maxs.z, corner.z))
            end
        end
    end

    for _, height in ipairs({0, 4, 8, 16, 32, 64}) do
        local candidate = position + Vector(0, 0, height)
        local trace = util.TraceHull({
            start = candidate,
            endpos = candidate,
            mins = mins,
            maxs = maxs,
            filter = {entity, self:GetOwner()},
            mask = MASK_SOLID,
        })

        if ( !trace.StartSolid and !trace.AllSolid and !trace.Hit ) then return candidate end
    end

    return position
end

--- Detaches while frozen, synchronizes the original physics body, then lets Reset restore motion.
---@realm server
---@param entity Entity
---@param context table
function SWEP:DetachAttachedCarry(entity, context)
    local position, angles = entity:GetPos(), entity:GetAngles()
    position = self:GetAttachedReleasePosition(entity, position, angles)
    entity:SetParent(nil)

    if ( !context.bParentAnimates ) then
        entity:RemoveEffects(EF_PARENT_ANIMATES)
    end

    entity:SetMoveType(context.moveType)
    entity:SetSolid(context.solid)
    entity:SetPos(position)
    entity:SetAngles(angles)

    local physics = entity:GetPhysicsObject()

    if ( IsValid(physics) ) then
        physics:SetPos(position)
        physics:SetAngles(angles)
        physics:SetVelocity(vector_origin)
        physics:AddAngleVelocity(-physics:GetAngleVelocity())
    end
end
