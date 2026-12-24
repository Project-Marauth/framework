local ADDON = ADDON

MARAUTH_SCENES_DURATION = 5
MARAUTH_SCENES_POSITION_RATE = 35
MARAUTH_SCENES_ANGLE_RATE = 1

marauth.scenes.runtime = marauth.scenes.runtime or {
    id = 0,
    startedAt = 0,
    endsAt = 0,
}

local nextScene = 0
--- Drives the main-menu scene camera, advancing through registered scenes and integrating their linear position/angle motion each frame.
---@realm client
---@param client Player The local player.
---@param origin Vector The default view origin.
---@param angles Angle The default view angles.
---@param fov number The default field of view.
---@param znear number The near clipping plane distance.
---@param zfar number The far clipping plane distance.
---@return table|nil view The overridden view table, or nil to leave the view unchanged.
function ADDON:CalcView(client, origin, angles, fov, znear, zfar)
    if ( !IsValid(marauth.ui.main) or !marauth.ui.main:IsVisible() ) then return end

    local scenes = marauth.scenes:GetActiveScene()
    if ( !scenes ) then return end

    local view = {}
    view.origin = origin
    view.angles = angles
    view.fov = fov

    if ( ( nextScene or 0 ) > CurTime() ) then
        local sceneData = scenes[MARAUTH_SCENES_ID]
        if ( !sceneData ) then
            marauth.util:PrintDebug("No scene data #1")
            return
        end

        local vDirection = sceneData.dir or Vector(2, 0, 0)
        MARAUTH_SCENES_ORIGIN = MARAUTH_SCENES_ORIGIN + (vDirection * FrameTime() * MARAUTH_SCENES_POSITION_RATE)

        local aDirection = sceneData.angleDir or Angle(0, 0, 0)
        MARAUTH_SCENES_ANGLE = MARAUTH_SCENES_ANGLE + (aDirection * FrameTime() * MARAUTH_SCENES_ANGLE_RATE)

        MARAUTH_SCENES_FOV = ( sceneData.fov or MARAUTH_SCENES_FOV )
    else
        nextScene = CurTime() + MARAUTH_SCENES_DURATION

        if ( scenes and scenes[MARAUTH_SCENES_ID + 1] != nil ) then
            MARAUTH_SCENES_ID = MARAUTH_SCENES_ID + 1
        else
            MARAUTH_SCENES_ID = 1
        end

        net.Start("marauth.scenes.request.scene")
            net.WriteUInt(MARAUTH_SCENES_ID, 16)
        net.SendToServer()

        local sceneData = scenes[MARAUTH_SCENES_ID]
        if ( !sceneData ) then
            marauth.util:PrintDebug("No scene data #2")
            return
        end

        MARAUTH_SCENES_ORIGIN = sceneData.pos or Vector(0, 0, 0)
        MARAUTH_SCENES_ANGLE = sceneData.ang or Angle(0, 0, 0)
        MARAUTH_SCENES_FOV = sceneData.fov or MARAUTH_SCENES_FOV

        marauth.scenes.runtime.id = MARAUTH_SCENES_ID
        marauth.scenes.runtime.startedAt = CurTime()
        marauth.scenes.runtime.endsAt = nextScene
    end

    view.origin = MARAUTH_SCENES_ORIGIN
    view.angles = MARAUTH_SCENES_ANGLE
    view.fov = MARAUTH_SCENES_FOV
    view.drawviewer = true

    return view
end
