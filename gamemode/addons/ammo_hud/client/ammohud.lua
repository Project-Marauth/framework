---@class marauth.ammohud
--- View model ammo counter rendered in 3D2D at the active weapon's muzzle attachment, oriented to face the local player's eye.
marauth.ammohud = marauth.ammohud or {}

-- World scale applied to the 3D2D plane before the user `ammohud.scale` multiplier. The counter sits at the muzzle (~tens of units in front of the eye) so it stays small.
local AMMO_HUD_BASE_SCALE = 0.04

-- Alpha approach rate (per second). Higher fades faster.
local AMMO_HUD_FADE_SPEED = 1
-- How long the counter lingers (seconds) after the last interaction before it fades back out.
local AMMO_HUD_LINGER = 1.5

-- Running fade state. Survives autorefresh so live edits don't pop the alpha.
marauth.ammohud.alpha = marauth.ammohud.alpha or 0
marauth.ammohud.lingerUntil = marauth.ammohud.lingerUntil or 0
marauth.ammohud.bWasRaised = marauth.ammohud.bWasRaised or false

--- Best-effort reload detection across the bases the gamemode ships (longsword `GetReloading`, engine/TFA `m_bInReload`).
---@realm client
---@param weapon Weapon Active weapon.
---@return boolean #True when the weapon is reloading.
local function isWeaponReloading(weapon)
    if ( isfunction(weapon.GetReloading) and weapon:GetReloading() ) then return true end
    if ( weapon:GetInternalVariable("m_bInReload") ) then return true end

    return false
end

--- Best-effort inspect detection for the longsword base: `Inspecting` covers the random auto-inspect, `NextInspectAllowed` covers the manual inspect plus its cooldown.
---@realm client
---@param weapon Weapon Active weapon.
---@return boolean #True when the weapon is playing an inspect animation.
local function isWeaponInspecting(weapon)
    if ( weapon.Inspecting ) then return true end

    local nextInspect = weapon.NextInspectAllowed

    return isnumber(nextInspect) and nextInspect > CurTime()
end

--- Best-effort firing detection: the next-primary-fire stamp sits in the future during/just after a shot.
---@realm client
---@param weapon Weapon Active weapon.
---@return boolean #True when the weapon has just fired.
local function isWeaponFiring(weapon)
    local nextPrimary = weapon:GetNextPrimaryFire()
    return isnumber(nextPrimary) and nextPrimary > CurTime()
end

--- Whether the ammo counter should draw this frame for the given weapon. Skips weapons without a clip (melee, tools) or without a primary ammo type, and exposes a `ShouldDrawAmmoHud` veto hook for other systems.
---@realm client
---@param client Player Local player.
---@param weapon Weapon Active weapon.
---@return boolean #True when the counter should render.
function marauth.ammohud:CanDraw(client, weapon)
    if ( !IsValid(client) or !IsValid(weapon) ) then return false end
    if ( !marauth.option:Get("ammohud.enabled", true) ) then return false end

    if ( weapon:Clip1() < 0 ) then return false end
    if ( weapon:GetPrimaryAmmoType() < 0 ) then return false end

    local override = hook.Run("ShouldDrawAmmoHud", client, weapon)
    if ( override == false ) then return false end

    return true
end

--- Advances the fade state for the current frame and returns the resulting alpha. The counter is only visible while the weapon is raised and the player is interacting with it (firing, reloading, inspecting, or having just raised it); each interaction refreshes a linger timer so the counter stays up briefly after the action ends, then fades out. While the weapon is lowered/holstered the target is forced to 0, so it is never shown holstered.
---@realm client
---@param client Player Local player.
---@param weapon Weapon Active weapon.
---@return number alpha Current fade alpha in the 0-1 range.
function marauth.ammohud:Update(client, weapon)
    local bRaised = !isfunction(client.IsWeaponRaised) or client:IsWeaponRaised()

    if ( bRaised and !self.bWasRaised ) then
        self.lingerUntil = CurTime() + AMMO_HUD_LINGER
    end

    self.bWasRaised = bRaised

    if ( bRaised and ( isWeaponFiring(weapon) or isWeaponReloading(weapon) or isWeaponInspecting(weapon) ) ) then
        self.lingerUntil = CurTime() + AMMO_HUD_LINGER
    end

    local bShow = bRaised and CurTime() < self.lingerUntil
    self.alpha = math.Approach(self.alpha, bShow and 1 or 0, FrameTime() * AMMO_HUD_FADE_SPEED)

    return self.alpha
end

--- Renders the ammo counter in 3D2D at the view model muzzle. Called from the `PostDrawViewModel` hook so it draws in the view model's own projection and lines up with the visible gun.
---@realm client
---@param viewModel Entity The view model being drawn.
---@param client Player View model owner (the local player).
---@param weapon Weapon Active weapon.
function marauth.ammohud:Draw(viewModel, client, weapon)
    if ( !IsValid(viewModel) ) then return end
    if ( !self:CanDraw(client, weapon) ) then return end

    local alpha = self:Update(client, weapon)
    if ( alpha <= 0 ) then return end

    local userScale = marauth.option:Get("ammohud.scale", 1)
    if ( userScale <= 0 ) then return end

    local muzzle = viewModel:LookupAttachment("muzzle")
    if ( !muzzle or muzzle <= 0 ) then return end

    local attachment = viewModel:GetAttachment(muzzle)
    if ( !attachment ) then return end

    local pos = attachment.Pos

    pos = pos + attachment.Ang:Right() * -6

    local angle = ( pos - EyePos() ):Angle()
    angle:RotateAroundAxis(angle:Forward(), 90)
    angle:RotateAroundAxis(angle:Right(), 90)

    local clip = weapon:Clip1()
    local reserve = client:GetAmmoCount(weapon:GetPrimaryAmmoType())
    local clipColor = clip > 0 and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_ERROR

    local clipFade = ColorAlpha(clipColor, clipColor.a * alpha)
    local reserveFade = ColorAlpha(MARAUTH_COLOR_WHITE_60, MARAUTH_COLOR_WHITE_60.a * alpha)

    cam.IgnoreZ(true)
    cam.Start3D2D(pos, angle, AMMO_HUD_BASE_SCALE * userScale)
        draw.SimpleText(marauth.language:Get("ammohud.clip", clip), "marauth.ammohud.count", 0, 0, clipFade, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
        draw.SimpleText(marauth.language:Get("ammohud.reserve", reserve), "marauth.ammohud.reserve", 0, 0, reserveFade, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    cam.End3D2D()
    cam.IgnoreZ(false)
end
