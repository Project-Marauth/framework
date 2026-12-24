MARAUTH_CONFIG_BUILDER_CAMERA_RATE = MARAUTH_CONFIG_BUILDER_CAMERA_RATE or 5
MARAUTH_CONFIG_BUILDER_CAMERA_HEARTBEAT = MARAUTH_CONFIG_BUILDER_CAMERA_HEARTBEAT or 1
MARAUTH_CONFIG_BUILDER_CAMERA_TIMEOUT = MARAUTH_CONFIG_BUILDER_CAMERA_TIMEOUT or 5

if ( SERVER ) then
    return
end

local EDITOR = marauth.builder.editor
local bShortcutHeld = false

marauth.option:Add("builder.editorKey", "number", KEY_F6, {
    networked = false,
    bKeybind = true,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.shared.category.build_mode",
    name = "@builder.shared.option.editor_key",
})

--- Requests a camera visibility session without changing the player's character state.
function EDITOR:StartCameraSession()
    self.cameraRequestSerial = (self.cameraRequestSerial or 0) + 1
    self.cameraRequestID = "editor.camera:" .. tostring(self.cameraRequestSerial)
    self.cameraSession = nil
    self.cameraLimits = nil
    self.nextCameraUpdate = 0
    self.nextCameraRequest = RealTime() + 1
    self.cameraSessionPending = true

    net.Start("marauth.builder.editor.session")
        net.WriteBool(true)
        net.WriteBool(false)
        net.WriteBool(self.cameraRequestID != nil)
        if ( self.cameraRequestID != nil ) then
            net.WriteString(self.cameraRequestID)
        end
    net.SendToServer()
end

--- Releases the camera origin and input capture when the workspace is hidden or closed.
function EDITOR:StopCameraSession()
    if ( self.cameraSession or self.cameraSessionPending ) then
        net.Start("marauth.builder.editor.session")
            net.WriteBool(false)
            net.WriteBool(self.cameraSession != nil)
            if ( self.cameraSession != nil ) then
                net.WriteString(self.cameraSession)
            end
            net.WriteBool(self.cameraRequestID != nil)
            if ( self.cameraRequestID != nil ) then
                net.WriteString(self.cameraRequestID)
            end
        net.SendToServer()
    end

    self.cameraSession = nil
    self.cameraRequestID = nil
    self.cameraLimits = nil
    self.cameraSessionPending = false
    self.lastCameraPosition = nil
    self.nextCameraRequest = nil
end

--- Maintains one camera origin using bounded movement updates and idle heartbeats.
function EDITOR:ThinkCameraSession()
    local client = LocalPlayer()

    if ( !IsValid(self.frame) or !self.frame:IsVisible() or !IsValid(client) or !marauth.builder:IsBuilding(client) or !client:Alive() ) then
        self:StopCameraSession()
        return
    end

    if ( !self.cameraSession ) then
        if ( RealTime() >= (self.nextCameraRequest or 0) ) then
            self:StartCameraSession()
        end

        return
    end

    if ( !self.camera or !isvector(self.camera.pos) or RealTime() < (self.nextCameraUpdate or 0) ) then
        return
    end

    local limits = self.cameraLimits or {}
    local rate = math.Clamp(tonumber(limits.rate) or 5, 1, 10)
    local heartbeat = math.Clamp(tonumber(limits.heartbeat) or 1, 0.2, 10)
    local position = self.camera.pos
    local bMoved = !self.lastCameraPosition or self.lastCameraPosition:DistToSqr(position) >= 1
    if ( !bMoved and RealTime() - (self.lastCameraSend or 0) < heartbeat ) then
        return
    end

    net.Start("marauth.builder.editor.camera")
        net.WriteString(self.cameraSession)
        net.WriteVector(position)
    net.SendToServer()

    self.lastCameraPosition = Vector(position.x, position.y, position.z)
    self.lastCameraSend = RealTime()
    self.nextCameraUpdate = RealTime() + 1 / rate
end

--- Recovers expired visibility without discarding edits, while honoring authoritative session revocation.
---@param identifier string|boolean
---@param reason? string
---@param limits? table
---@param requestID? string
---@param state? string
function EDITOR:ReceiveCameraSession(identifier, reason, limits, requestID, state)
    if ( requestID != nil and requestID != self.cameraRequestID ) then
        return
    end

    self.cameraSessionPending = false

    if ( !isstring(identifier) or identifier == "" ) then
        self.cameraSession = nil
        local client = LocalPlayer()

        if ( state == "expired" and IsValid(self.frame) and self.frame:IsVisible() and IsValid(client) and marauth.builder:IsBuilding(client) and client:Alive() ) then
            self:StartCameraSession()
            return
        end

        if ( isstring(reason) and reason != "" ) then
            marauth.notifications:Add(reason, 5, MARAUTH_TYPE_NOTICE)
        end

        if ( self.Close ) then
            self:Close()
        end

        return
    end

    if ( !IsValid(self.frame) or !self.frame:IsVisible() ) then
        net.Start("marauth.builder.editor.session")
            net.WriteBool(false)
            net.WriteBool(identifier != nil)
            if ( identifier != nil ) then
                net.WriteString(identifier)
            end
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
        net.SendToServer()

        return
    end

    self.cameraSession = identifier
    self.cameraLimits = istable(limits) and limits or nil
    self.nextCameraUpdate = 0
    self.nextCameraRequest = nil
    self.lastCameraPosition = nil
end

net.Receive("marauth.builder.editor.session", function()
    local identifier = net.ReadType()
    local reason = net.ReadString()

    local limits
    if ( net.ReadBool() ) then
        limits = net.ReadTable()
    end

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    local state
    if ( net.ReadBool() ) then
        state = net.ReadString()
    end

    EDITOR:ReceiveCameraSession(identifier, reason, limits, requestID, state)
end)

hook.Add("Think", "marauth.builder.editor.camera", function()
    EDITOR:ThinkCameraSession()
    local key = marauth.option:Get("builder.editorKey", KEY_F6)
    local bDown = isnumber(key) and key > 0 and input.IsKeyDown(key)
    local focus = vgui.GetKeyboardFocus()
    local bTyping = IsValid(focus) and isfunction(focus.GetValue) and isfunction(focus.SetText)
    if ( bDown and !bShortcutHeld and !bTyping and !gui.IsGameUIVisible() and EDITOR.Toggle ) then
        EDITOR:Toggle()
    end

    bShortcutHeld = bDown
end)

hook.Add("CreateMove", "marauth.builder.editor.input", function(command)
    if ( !IsValid(EDITOR.frame) or !EDITOR.frame:IsVisible() or !marauth.builder:IsBuilding(LocalPlayer()) ) then
        return
    end

    command:ClearMovement()
    command:ClearButtons()
end)

hook.Add("OnReloaded", "marauth.builder.editor.camera.cleanup", function()
    EDITOR:StopCameraSession()

    if ( EDITOR.Close ) then
        EDITOR:Close()
    end
end)
