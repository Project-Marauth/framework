---@class marauth.director
--- Camera capture helper. Provides a convenience: when the editor's "Capture from view" button is pressed, snapshots the local player's eye pos/ang and a chosen FOV. Also exposes an "arm and dim" flow: the editor stays visible at low alpha so the user can frame the shot in-world while still seeing the editor, then pressing F4 (or re-running `marauth_director`) commits the captured view and restores the editor to full opacity.
marauth.director = marauth.director or {}
marauth.director.capture = marauth.director.capture or {
    bArmed = false,
    fov    = MARAUTH_DIRECTOR_DEFAULT_FOV,
}

MARAUTH_DIRECTOR_CAPTURE_KEY = MARAUTH_DIRECTOR_CAPTURE_KEY or KEY_F4
MARAUTH_DIRECTOR_DIM_ALPHA = 64   -- ~25% opacity for the armed editor
-- Alpha units per second during a fade.
MARAUTH_DIRECTOR_FADE_SPEED = 800

--- Returns the current eye pos/ang and configured capture FOV.
---@realm client
---@return Vector pos The local player's eye position.
---@return Angle ang The local player's eye angles.
---@return number fov The configured capture field of view.
function marauth.director:CaptureFromView()
    local client = marauth.client
    if ( !IsValid(client) ) then
        return Vector(0, 0, 0), Angle(0, 0, 0), MARAUTH_DIRECTOR_DEFAULT_FOV
    end

    return client:EyePos(), client:EyeAngles(), self.capture.fov or MARAUTH_DIRECTOR_DEFAULT_FOV
end

--- Sets the FOV used by future captures.
---@realm client
---@param fov number The field of view, clamped to 1..179.
function marauth.director:SetCaptureFOV(fov)
    if ( !isnumber(fov) ) then return end

    self.capture.fov = math.Clamp(fov, 1, 179)
end

--- Releases input from the editor frame so the player can fly around. The frame stays painted at low alpha; commit with `:FinishCapture()`.
---@realm client
function marauth.director:ArmCapture()
    self.capture.bArmed = true

    local editor = self.editor
    if ( IsValid(editor) ) then
        editor:SetMouseInputEnabled(false)
        editor:SetKeyboardInputEnabled(false)
        editor.targetAlpha = MARAUTH_DIRECTOR_DIM_ALPHA
        gui.EnableScreenClicker(false)
    end

    chat.AddText(Color(120, 200, 255), marauth.language:Get("director.chat.tag"), color_white,
        marauth.language:Get("director.capture.armed"))
end

--- Cancels the armed state without committing.
---@realm client
function marauth.director:DisarmCapture()
    self.capture.bArmed = false
end

--- Returns true while the editor is dimmed and waiting for a commit.
---@realm client
---@return boolean bArmed Whether a capture is currently armed.
function marauth.director:IsCaptureArmed()
    return self.capture.bArmed == true
end

--- Captures the current view, fires `DirectorCaptureCommitted`, and restores the editor frame to full opacity and input.
---@realm client
function marauth.director:FinishCapture()
    if ( !self.capture.bArmed ) then return end

    self:DisarmCapture()

    local pos, ang, fov = self:CaptureFromView()
    hook.Run("DirectorCaptureCommitted", pos, ang, fov)

    local editor = self.editor
    if ( IsValid(editor) ) then
        editor:SetMouseInputEnabled(true)
        editor:SetKeyboardInputEnabled(true)
        editor.targetAlpha = 255
        editor:MakePopup()
        gui.EnableScreenClicker(true)
    end
end

--- Console command: marauth_director_capture_finish Commits an armed view capture.
---@realm client
concommand.Add("marauth_director_capture_finish", function()
    marauth.director:FinishCapture()
end)
