local BUILDER = marauth.builder
BUILDER.editorCameraSessions = BUILDER.editorCameraSessions or {}

--- Returns the server's bounded camera traffic and expiry settings.
---@return table
function BUILDER:GetEditorCameraLimits()
    local timeout = math.Clamp(tonumber(MARAUTH_CONFIG_BUILDER_CAMERA_TIMEOUT) or 5, 2, 30)
    return {
        rate = math.Clamp(tonumber(MARAUTH_CONFIG_BUILDER_CAMERA_RATE) or 5, 1, 10),
        heartbeat = math.Clamp(tonumber(MARAUTH_CONFIG_BUILDER_CAMERA_HEARTBEAT) or 1, 0.2, math.min(10, timeout / 2)),
        timeout = timeout,
    }
end

--- Returns a live authorized camera session and expires stale or invalid authority.
---@param client Player
---@return table|nil
function BUILDER:GetEditorCameraSession(client)
    local session = self.editorCameraSessions[client]
    if ( !session ) then
        return
    end

    local timeout = math.Clamp(tonumber(MARAUTH_CONFIG_BUILDER_CAMERA_TIMEOUT) or 5, 2, 30)
    local bAuthorized = IsValid(client) and client:Alive() and self:IsBuilding(client)

    if ( !bAuthorized or RealTime() - session.lastSeen > timeout ) then
        self.editorCameraSessions[client] = nil

        if ( IsValid(client) ) then
            local state = bAuthorized and "expired" or "denied"
            local reason = bAuthorized and "@builder.server.camera.expired" or "@builder.server.camera.ended"

            net.Start("marauth.builder.editor.session")
                net.WriteType(false)
                net.WriteString(reason)
                net.WriteBool(false)
                net.WriteBool(session.requestID != nil)
                if ( session.requestID != nil ) then
                    net.WriteString(session.requestID)
                end
                net.WriteBool(state != nil)
                if ( state != nil ) then
                    net.WriteString(state)
                end
            net.Send(client)
        end

        return
    end

    return session
end

--- Clears visibility sessions on reload without modifying saved layouts or player state.
function BUILDER:ClearEditorCameraSessions()
    for client, session in pairs(self.editorCameraSessions) do
        if ( IsValid(client) ) then
            net.Start("marauth.builder.editor.session")
                net.WriteType(false)
                net.WriteString("")
                net.WriteBool(false)
                net.WriteBool(session.requestID != nil)
                if ( session.requestID != nil ) then
                    net.WriteString(session.requestID)
                end
                net.WriteBool(true)
                net.WriteString("reload")
            net.Send(client)
        end
    end

    self.editorCameraSessions = {}
end

net.Receive("marauth.builder.editor.session", function(len, client)
    local bOpen = net.ReadBool()

    local identifier
    if ( net.ReadBool() ) then
        identifier = net.ReadString()
    end

    local requestID
    if ( net.ReadBool() ) then
        requestID = net.ReadString()
    end

    if ( !isbool(bOpen) or requestID != nil and (!isstring(requestID) or requestID == "" or #requestID > 128 or string.find(requestID, "%z")) ) then
        return
    end

    if ( !bOpen ) then
        local current = BUILDER.editorCameraSessions[client]
        if ( current and (identifier == nil or identifier == current.id) and (requestID == nil or requestID == current.requestID) ) then
            BUILDER.editorCameraSessions[client] = nil
        end

        return
    end

    if ( !BUILDER:IsBuilding(client) or !client:Alive() ) then
        net.Start("marauth.builder.editor.session")
            net.WriteType(false)
            net.WriteString("@builder.server.camera.enter_build")
            net.WriteBool(false)
            net.WriteBool(requestID != nil)
            if ( requestID != nil ) then
                net.WriteString(requestID)
            end
            net.WriteBool(true)
            net.WriteString("denied")
        net.Send(client)

        return
    end

    local current = BUILDER:GetEditorCameraSession(client)
    if ( current ) then
        local bNewRequest = current.requestID != requestID
        current.requestID = requestID

        if ( bNewRequest or RealTime() >= (current.nextReply or 0) ) then
            current.nextReply = RealTime() + 0.2

            local limits = BUILDER:GetEditorCameraLimits()

            net.Start("marauth.builder.editor.session")
                net.WriteType(current.id)
                net.WriteString("")
                net.WriteBool(limits != nil)
                if ( limits != nil ) then
                    net.WriteTable(limits)
                end
                net.WriteBool(requestID != nil)
                if ( requestID != nil ) then
                    net.WriteString(requestID)
                end
                net.WriteBool(false)
            net.Send(client)
        end

        return
    end

    local session = {
        id = BUILDER:NewID(),
        requestID = requestID,
        lastSeen = RealTime(),
        nextUpdate = 0,
        nextReply = RealTime() + 0.2,
    }
    BUILDER.editorCameraSessions[client] = session

    local limits = BUILDER:GetEditorCameraLimits()

    net.Start("marauth.builder.editor.session")
        net.WriteType(session.id)
        net.WriteString("")
        net.WriteBool(limits != nil)
        if ( limits != nil ) then
            net.WriteTable(limits)
        end
        net.WriteBool(requestID != nil)
        if ( requestID != nil ) then
            net.WriteString(requestID)
        end
        net.WriteBool(false)
    net.Send(client)
end)

--- Counts authenticated, bounded camera contact separately from accepting an in-world visibility origin.
net.Receive("marauth.builder.editor.camera", function(len, client)
    local identifier = net.ReadString()
    local position = net.ReadVector()

    local session = BUILDER:GetEditorCameraSession(client)
    if ( !session or identifier != session.id or !isvector(position) or !BUILDER:IsFiniteTransform(position) ) then
        return
    end

    local time = RealTime()

    if ( time < session.nextUpdate ) then
        return
    end

    local rate = math.Clamp(tonumber(MARAUTH_CONFIG_BUILDER_CAMERA_RATE) or 5, 1, 10)
    session.lastSeen = time
    session.nextUpdate = time + 1 / rate

    if ( util.IsInWorld(position) ) then
        session.position = Vector(position.x, position.y, position.z)
    end
end)

hook.Add("ShouldCullTransmit", "marauth.builder.editor.transmit", function(client)
    if ( BUILDER:GetEditorCameraSession(client) ) then return false end
end)

hook.Add("SetupPlayerVisibility", "marauth.builder.editor.visibility", function(client)
    local session = BUILDER:GetEditorCameraSession(client)
    if ( !session or !session.position or client:TestPVS(session.position) ) then
        return
    end

    AddOriginToPVS(session.position)
end)

hook.Add("StartCommand", "marauth.builder.editor.input", function(client, command)
    if ( !BUILDER:GetEditorCameraSession(client) ) then
        return
    end

    command:ClearMovement()
    command:ClearButtons()
end)

hook.Add("Think", "marauth.builder.editor.session.expiry", function()
    for client in pairs(BUILDER.editorCameraSessions) do
        BUILDER:GetEditorCameraSession(client)
    end
end)

hook.Add("PlayerDeath", "marauth.builder.editor.session.death", function(client)
    BUILDER.editorCameraSessions[client] = nil
end)

hook.Add("PlayerDisconnected", "marauth.builder.editor.session.disconnect", function(client)
    BUILDER.editorCameraSessions[client] = nil
end)

hook.Add("OnReloaded", "marauth.builder.editor.session.reload", function()
    BUILDER:ClearEditorCameraSessions()
end)
