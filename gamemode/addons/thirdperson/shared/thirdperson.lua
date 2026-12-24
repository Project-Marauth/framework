---@class marauth.thirdperson
--- Third-person camera subsystem: eligibility gating, head-bone lookup, and shared camera state.
---@field state table Per-frame camera state (current position, angles, FOV, free-look angle, crouch factor).
marauth.thirdperson = marauth.thirdperson or {}
marauth.thirdperson.state = marauth.thirdperson.state or {}

if ( !CLIENT ) then return end

--- Looks up the head-bone position and angle of an entity. Mirrors the bone-lookup in [src/services/character/cl_ui_nameplate.lua:153] but returns the matrix transform rather than a 2D draw point. Returns nil on lookup failure (custom models without the Valve skeleton).
---@realm client
---@param ent Entity Living/ragdoll entity to query.
---@return Vector|nil head World position of the head bone.
---@return Angle|nil head World angle of the head bone.
function marauth.thirdperson:GetHeadTransform(ent)
    if ( !IsValid(ent) ) then return end

    local boneIndex = ent:LookupBone("ValveBiped.Bip01_Head1")
    if ( !boneIndex ) then return end

    ent:SetupBones()

    local matrix = ent:GetBoneMatrix(boneIndex)
    if ( !matrix ) then return end

    return matrix:GetTranslation(), matrix:GetAngles()
end

--- Master gate for third-person eligibility. All `ADDON:CalcView` branches go through this; downstream hooks read the same answer via `marauth.thirdperson:IsActive()`.
---@realm client
---@param client Player Local player.
---@return boolean bActive true if third person should render this frame.
function marauth.thirdperson:CanOverrideView(client)
    if ( !IsValid(client) ) then return false end
    if ( !client:Alive() ) then return false end
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then return false end
    if ( IsValid(client:GetVehicle()) ) then return false end
    if ( client:GetObserverMode() != OBS_MODE_NONE ) then return false end
    if ( client:GetViewEntity() != client ) then return false end

    local serverGate = GetConVar("marauth_thirdperson_allowed")
    if ( serverGate and !serverGate:GetBool() ) then return false end

    local weapon = client:GetActiveWeapon()
    if ( IsValid(weapon) and weapon.AllowThirdperson == false ) then return false end

    if ( IsValid(marauth.ui.main) and marauth.ui.main:IsVisible() ) then return false end

    if ( !marauth.option:Get("thirdperson.enabled", false) ) then return false end

    local override = hook.Run("ShouldDrawThirdPerson", client)
    if ( override == false ) then return false end

    return true
end

--- Releases the orbit camera state so the next activation re-seeds from the player's eye instead of resuming the pose the camera held when it was last released. The position and angle are seeded from the eye rather than cleared, so the smoothing lerps ease outwards from the head on the frame third person re-engages.
---@realm client
---@param client Player Local player.
---@param origin? Vector Engine-computed eye origin, when the caller already has one.
---@param angles? Angle Engine-computed eye angles, when the caller already has one.
function marauth.thirdperson:ResetState(client, origin, angles)
    local state = self.state
    local bValid = IsValid(client)

    state.curPos = origin or ( bValid and client:EyePos() ) or nil
    state.curAng = angles or ( bValid and client:EyeAngles() ) or nil
    state.curFOV = 0
    state.crouchFactor = 0
    state.camAng = nil
    state.bodyYaw = nil
end

--- Camera modes the `thirdperson.mode` option accepts. Orbit and free roam both steer the camera with the mouse apart from the eyes; they differ in where the body turns: orbit turns it to the camera whenever the player moves, free roam turns it to the direction of travel. Head locks the camera to the head bone and takes its angles from the eyes, like classic, so the body is never steered.
marauth.thirdperson.modes = {
    orbit = true,
    free = true,
    classic = true,
    head = true,
}

--- Reads the active camera mode, falling back to classic when the option holds a value that is not a known mode.
---@realm client
---@return string mode `"orbit"`, `"free"`, `"classic"` or `"head"`.
function marauth.thirdperson:GetMode()
    local mode = marauth.option:Get("thirdperson.mode", "classic")
    if ( !self.modes[mode] ) then return "classic" end

    return mode
end

--- Whether the camera takes its angles straight from the engine eyes (classic and head), leaving mouse look to the engine and the body unsteered.
---@realm client
---@return boolean bEyeAngles true for the classic and head modes.
function marauth.thirdperson:UsesEyeAngles()
    local mode = self:GetMode()

    return mode == "classic" or mode == "head"
end

--- Convenience accessor for callers outside the addon (HUD, weapons). The answer is kept for the rest of the frame, because the view model and the input hooks ask once per predicted command.
---@realm client
---@return boolean bActive true if the local player is currently rendering in third person.
function marauth.thirdperson:IsActive()
    local frame = FrameNumber()
    if ( self.activeFrame != frame ) then
        self.activeFrame = frame
        self.bActive = self:CanOverrideView(marauth.client)
    end

    return self.bActive
end
