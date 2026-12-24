local FOCUS_HEIGHTS = {
    face = 0.95,
    chest = 0.6,
    body = 0,
}

--- Smoothly centers the target with a close zoom without changing gameplay aim or camera origin; the player's preferences decide whether the view turns, where on a person it aims, how far it zooms, and how fast it eases.
hook.Add("MarauthAdjustFirstPersonView", "marauth.entityMenu.MarauthAdjustFirstPersonView", function(client, view)
    local panel = marauth.entityMenu.panel
    if ( !IsValid(panel) ) then return end

    local preferences = panel.preferences
    local target = panel.target
    local bPlayer = IsValid(target) and target:IsPlayer() or panel.bCameraPlayer
    panel.bCameraPlayer = bPlayer

    local focus = math.ease.InOutSine(math.Clamp(panel.focus, 0, 1))
    local zoom = (bPlayer and preferences.zoomPeople or preferences.zoomObjects) / 100
    view.fov = Lerp(focus, view.fov, view.fov * (1 - zoom))
    if ( !preferences.cameraFocus ) then return end

    if ( IsValid(target) ) then
        local position = target:WorldSpaceCenter()
        if ( bPlayer ) then
            local eyes, center = panel:GetStandingPoints()
            position = LerpVector(FOCUS_HEIGHTS[preferences.focusPoint] or FOCUS_HEIGHTS.face, center, eyes)
        end

        local desired = (position - view.origin):Angle()
        desired.p = math.Clamp(math.NormalizeAngle(desired.p) + (panel.cameraPitch or 0), -80, 80)
        desired.y = math.NormalizeAngle(desired.y + (panel.cameraYaw or 0))
        desired.r = view.angles.r

        local fraction = 1 - math.exp(-FrameTime() * 10 * preferences.cameraSpeed)
        panel.cameraAngles = LerpAngle(fraction, panel.cameraAngles or view.angles, desired)
    end

    if ( !panel.cameraAngles ) then return end

    view.angles = LerpAngle(focus, view.angles, panel.cameraAngles)
end)

--- Prevents mouse motion from changing aim while the cursor is selecting an action, and hands aim back as soon as the menu starts closing so a slow camera never leaves the mouse dead.
hook.Add("InputMouseApply", "marauth.entityMenu.InputMouseApply", function()
    local panel = marauth.entityMenu.panel
    if ( IsValid(panel) and !panel.bClosing ) then return true end
end)

--- Tears down the popup on reload so old callbacks cannot survive new action registrations.
hook.Add("OnReloaded", "marauth.entityMenu.OnReloaded", function()
    if ( IsValid(marauth.entityMenu.panel) ) then marauth.entityMenu.panel:Remove() end
end)
