--- Resolves optional entity-specific carry settings without changing pickup permissions.
---@realm shared
---@param target Entity
---@return table profile
function SWEP:GetCarryProfile(target)
    if ( !IsValid(target) ) then return {} end

    local profile = hook.Run("GetHandsCarryProfile", self, target, self:GetOwner())

    if ( profile == nil and isfunction(target.GetHandsCarryProfile) ) then
        profile = target:GetHandsCarryProfile(self, self:GetOwner())
    end

    if ( !istable(profile) ) then return {} end

    return {
        attachment = isstring(profile.attachment) and profile.attachment != "" and #profile.attachment <= 64 and profile.attachment or nil,
        localGrip = isvector(profile.localGrip) and Vector(profile.localGrip) or nil,
        angleOffset = isangle(profile.angleOffset) and Angle(profile.angleOffset) or nil,
        bUpright = profile.bUpright == true,
        distance = isnumber(profile.distance) and math.Clamp(profile.distance, 24, 96) or nil,
        heightOffset = isnumber(profile.heightOffset) and math.Clamp(profile.heightOffset, -48, 48) or 0,
        lerpSpeed = isnumber(profile.lerpSpeed) and math.Clamp(profile.lerpSpeed, 1, 20) or nil,
        constraint = profile.constraint == "weld" and "weld" or ( profile.constraint == "ballsocket" and "ballsocket" or nil ),
    }
end

--- Shares reach and physics eligibility between ordinary grabs and external server requests.
---@realm shared
---@param target Entity
---@param position Vector Visible grab point.
---@return boolean
function SWEP:CanPickupTarget(target, position)
    local owner = self:GetOwner()

    if ( !marauth.util:IsValidPlayer(owner) or !owner:Alive() or !IsValid(target) or !isvector(position)
        or self:IsCarrying() or target:GetMoveType() == MOVETYPE_NONE ) then
        return false
    end

    if ( owner:EyePos():DistToSqr(position) > self:GetRange(target) ^ 2 ) then
        return false
    end

    local physics = target:GetPhysicsObject()

    return IsValid(physics) and physics:IsMoveable() and !physics:HasGameFlag(FVPHYSICS_PLAYER_HELD)
        and ( !SERVER or !target:IsPlayerHolding() ) and self:AllowPickup(target)
end
