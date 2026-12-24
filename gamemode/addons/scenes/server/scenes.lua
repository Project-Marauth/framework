--- Seconds a requested scene stays in force. The main menu asks for the next scene every `MARAUTH_SCENES_DURATION` seconds while it is open, so a scene nobody asked for again means the menu has closed.
local SCENE_LEASE = 12

--- Handles a client request for a scene by id, stores it on the client and sends it back.
---@realm server
---@param client Player Player requesting the scene.
---@param id any Identifier of the scene within the active map's scene table.
net.Receive("marauth.scenes.request.scene", function(len, client)
    local id = net.ReadUInt(16)

    local sceneData = marauth.scenes:GetActiveScene()
    if ( sceneData and sceneData[id] ) then
        client.marauth = client.marauth or {}
        client.marauth.scenes = client.marauth.scenes or {}
        client.marauth.scenes.current = sceneData[id]
        client.marauth.scenes.expires = CurTime() + SCENE_LEASE

        net.Start("marauth.scenes.send.scene")
            net.WriteUInt(id, 16)
            net.WriteTable(sceneData[id])
        net.Send(client)
    end
end)

--- Returns the scene a player is watching from the main menu, or nil once their menu has stopped asking for one. Without the lease a player who closed the menu kept the scene for the whole session, which switched their transmit culling off and kept the menu camera's PVS networked to them.
---@realm server
---@param client Player
---@return table|nil sceneData
function marauth.scenes:GetViewedScene(client)
    local state = client.marauth and client.marauth.scenes
    if ( !state or !state.current ) then return end

    if ( ( state.expires or 0 ) < CurTime() ) then
        state.current = nil
        return
    end

    return state.current
end
