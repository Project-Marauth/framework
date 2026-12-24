MARAUTH_SCENES_ORIGIN = Vector(0, 0, 0)
MARAUTH_SCENES_ANGLE = Angle(0, 0, 0)
MARAUTH_SCENES_FOV = 45
MARAUTH_SCENES_ID = 1

--- Receives the server's acknowledgement of the active scene index.
---@realm client
---@param id number The scene index sent by the server.
net.Receive("marauth.scenes.send.scene", function()
    local id = net.ReadUInt(16)

    marauth.util:PrintDebug("Received scene id: " .. id)
end)
