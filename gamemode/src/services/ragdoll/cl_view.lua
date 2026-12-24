marauth.ragdoll = marauth.ragdoll or {}

--- Rides the body's eyes with caller-selected view angles, defaulting to mouse-look.
---@realm client
---@param client Player The local player.
---@param origin Vector Default view origin.
---@param angles Angle Default view angles.
---@param fov number Default field of view.
---@return table|nil view
function marauth.ragdoll:CalcView(client, origin, angles, fov)
    if ( !self:IsRagdolled(client) ) then return end

    local body = self:GetBody(client)
    if ( !IsValid(body) ) then return end

    local viewAngles = hook.Run("GetPlayerRagdollViewAngles", client, body, angles)
    if ( !isangle(viewAngles) ) then viewAngles = angles end

    return {
        origin = self:GetBodyEyePos(body) - viewAngles:Forward() * 4,
        angles = viewAngles,
        fov = fov,
        drawviewer = true,
    }
end

--- Releases the view addon's hold on the camera while down. `marauth.view:GetCameraOwner` reports this as a hard owner and returns no view of its own.
---@realm client
---@param client Player The local player.
---@return boolean|nil bBlock
function marauth.ragdoll:ShouldHeadbob(client)
    if ( !self:IsRagdolled(client) ) then return end

    return false
end

--- Releases the third-person addon's hold on the camera while down. Its own comment names ragdoll-takeover systems as the intended consumer of this veto.
---@realm client
---@param client Player The local player.
---@return boolean|nil bBlock
function marauth.ragdoll:ShouldDrawThirdPerson(client)
    if ( !self:IsRagdolled(client) ) then return end

    return false
end

--- Keeps the player model out of the view while down. The player entity is hidden server-side anyway; this keeps the framework's aim trace on its simple path.
---@realm client
---@param client Player The local player.
---@return boolean|nil bBlock
function marauth.ragdoll:ShouldDrawLocalPlayer(client)
    if ( !self:IsRagdolled(client) ) then return end

    return false
end

--- Hides attached player models independently of transient engine visibility flags.
---@realm client
---@param client Player
---@return boolean|nil bHide
function marauth.ragdoll:ShouldHidePlayer(client)
    if ( self:IsRagdolled(client) ) then return true end
end

hook.Add("PrePlayerDraw", "marauth.ragdoll.HidePlayer", function(client)
    return marauth.ragdoll:ShouldHidePlayer(client)
end)

hook.Add("CalcView", "marauth.ragdoll.View", function(client, origin, angles, fov)
    return marauth.ragdoll:CalcView(client, origin, angles, fov)
end)

hook.Add("ShouldHeadbob", "marauth.ragdoll.Headbob", function(client)
    return marauth.ragdoll:ShouldHeadbob(client)
end)

hook.Add("ShouldDrawThirdPerson", "marauth.ragdoll.ThirdPerson", function(client)
    return marauth.ragdoll:ShouldDrawThirdPerson(client)
end)

hook.Add("ShouldDrawLocalPlayer", "marauth.ragdoll.LocalPlayer", function(client)
    return marauth.ragdoll:ShouldDrawLocalPlayer(client)
end)
