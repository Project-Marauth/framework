--- First-person view model tilt for the weapon-raise system. While the local player's weapon is lowered (`!PLAYER:IsWeaponRaised()`), the view model eases into a lowered offset + cant so the lowered state reads in first person the same way the third-person pose does. Driven entirely client-side off the raise syncvar; the offset is layered on top of whatever the weapon itself positions, so per-weapon view model code (e.g. the longsword base's `GetViewModelPosition`) still runs.

--- Replicates the engine-default `GM:CalcViewModelView` so per-weapon `GetViewModelPosition` / `CalcViewModelView` still position the model before we layer the lowered tilt on top. Returning non-nil from our hook suppresses the default gamemode method, so we have to run these ourselves or weapons lose their custom view model placement.
---@realm client
---@param weapon Weapon Active weapon being drawn.
---@param vm Entity View model entity.
---@param oldPos Vector Pre-calc eye position.
---@param oldAng Angle Pre-calc eye angles.
---@param pos Vector Engine-suggested view model position.
---@param ang Angle Engine-suggested view model angles.
---@return Vector pos View model position after the weapon's own offsets.
---@return Angle ang View model angles after the weapon's own offsets.
local function resolveWeaponView(weapon, vm, oldPos, oldAng, pos, ang)
    if ( !IsValid(weapon) ) then return pos, ang end

    local owner = weapon:GetOwner()
    if ( !IsValid(owner) or !owner:IsPlayer() ) then return pos, ang end

    if ( isfunction(weapon.GetViewModelPosition) ) then
        local newPos, newAng = weapon:GetViewModelPosition(pos * 1, ang * 1)
        pos = newPos or pos
        ang = newAng or ang
    end

    if ( isfunction(weapon.CalcViewModelView) ) then
        local newPos, newAng = weapon:CalcViewModelView(vm, oldPos, oldAng, pos, ang)
        pos = newPos or pos
        ang = newAng or ang
    end

    return pos, ang
end

--- Whether the engine is replaying predicted commands. It asks for the view model placement once per predicted command, a dozen times a frame at a low frame rate, although only the call made outside prediction places the model on screen.
---@realm client
---@return boolean bPredicting
local function isPredicting()
    return CurTime() != UnPredictedCurTime()
end

--- `CalcViewModelView` delegate. Lets the weapon position its own view model first, then eases in the lowered offset + cant from `MARAUTH_CONFIG_RAISE_VM_*` (or the per-SWEP `LoweredViewModelPos` / `LoweredViewModelAng` overrides) based on the owner's raise state. The eased fraction lives on the weapon so it resets cleanly on a weapon switch. A SWEP can opt out entirely with `SWEP.NoLoweredViewModel = true`. Both overrides are type-checked and a malformed one falls back to the config default, so a SWEP that wants no cant has to say `Angle(0, 0, 0)` rather than `0`. Calls made during prediction reuse the placement from the last drawn frame instead of running the weapon's sway, bob and attachment lookups again, which also keeps per-call easing from speeding up as the frame rate drops.
---@realm client
---@param weapon Weapon Active weapon being drawn.
---@param vm Entity View model entity.
---@param oldPos Vector Pre-calc eye position.
---@param oldAng Angle Pre-calc eye angles.
---@param pos Vector Engine-suggested view model position.
---@param ang Angle Engine-suggested view model angles.
---@return Vector pos Final view model position.
---@return Angle ang Final view model angles.
function marauth.animation:CalcViewModelView(weapon, vm, oldPos, oldAng, pos, ang)
    if ( marauth.thirdperson and marauth.thirdperson:IsActive() ) then return pos, ang end

    if ( isPredicting() ) then
        if ( IsValid(weapon) and weapon.marauthVMPos ) then return weapon.marauthVMPos, weapon.marauthVMAng end

        return pos, ang
    end

    pos, ang = resolveWeaponView(weapon, vm, oldPos, oldAng, pos, ang)

    if ( !IsValid(weapon) ) then return pos, ang end

    local owner = weapon:GetOwner()
    local bLowered = IsValid(owner) and isfunction(owner.IsWeaponRaised) and !owner:IsWeaponRaised()
    if ( weapon.NoLoweredViewModel ) then bLowered = false end

    local target = bLowered and 1 or 0
    local frac = Lerp(RealFrameTime() * MARAUTH_CONFIG_RAISE_VM_SPEED, weapon.marauthVMLoweredFrac or 0, target)
    weapon.marauthVMLoweredFrac = frac

    if ( frac > 0.001 ) then
        local offPos = isvector(weapon.LoweredViewModelPos) and weapon.LoweredViewModelPos or MARAUTH_CONFIG_RAISE_VM_POS
        local offAng = isangle(weapon.LoweredViewModelAng) and weapon.LoweredViewModelAng or MARAUTH_CONFIG_RAISE_VM_ANG

        ang:RotateAroundAxis(ang:Up(), offAng.y * frac)
        ang:RotateAroundAxis(ang:Right(), offAng.p * frac)
        ang:RotateAroundAxis(ang:Forward(), offAng.r * frac)

        local right, forward, up = ang:Right(), ang:Forward(), ang:Up()
        local x, y, z = offPos.x * frac, offPos.y * frac, offPos.z * frac

        pos = Vector(
            pos.x + right.x * x + forward.x * y + up.x * z,
            pos.y + right.y * x + forward.y * y + up.y * z,
            pos.z + right.z * x + forward.z * y + up.z * z
        )
    end

    local adjustedPos, adjustedAng = hook.Run("MarauthAdjustViewModelView", weapon, vm, oldPos, oldAng, pos, ang)
    if ( isvector(adjustedPos) ) then pos = adjustedPos end
    if ( isangle(adjustedAng) ) then ang = adjustedAng end

    self:StoreViewModelFrame(weapon, pos, ang)

    return pos, ang
end

--- Records the final viewmodel transform and render frame for consumers of the weapon placement pipeline. The weapon keeps one vector and one angle that are written over each frame, so recording allocates nothing; read them during the frame, or copy them to keep them.
---@realm client
---@param weapon Weapon Active weapon being drawn.
---@param pos Vector Final view model position.
---@param ang Angle Final view model angles.
function marauth.animation:StoreViewModelFrame(weapon, pos, ang)
    if ( isvector(weapon.marauthVMPos) ) then
        weapon.marauthVMPos:Set(pos)
    else
        weapon.marauthVMPos = Vector(pos)
    end

    if ( isangle(weapon.marauthVMAng) ) then
        weapon.marauthVMAng:Set(ang)
    else
        weapon.marauthVMAng = Angle(ang)
    end

    weapon.marauthVMFrame = FrameNumber()
end

hook.Add("CalcViewModelView", "marauth.animation.CalcViewModelView", function(weapon, vm, oldPos, oldAng, pos, ang)
    return marauth.animation:CalcViewModelView(weapon, vm, oldPos, oldAng, pos, ang)
end)
