--- Handles the initial player spawn: seeds the client's `marauth` table and opens the main UI. Falls back to `LocalPlayer()` when the payload carries no player.
---@realm client
---@param client Player The local player that spawned.
net.Receive("marauth.player.spawn.initial", function()
    local client
    if ( net.ReadBool() ) then
        client = net.ReadPlayer()
    end

    local run = function(client)
        local clientTable = client:GetTable() or client
        clientTable.marauth = clientTable.marauth or {}

        marauth.boot:WhenReady(function()
            vgui.Create("marauth.main")
        end)
    end

    run(IsValid(client) and client or LocalPlayer())
end)

--- Forwards a server-sent chat payload into `chat.AddText`, resolving phrase references in the local language.
---@realm client
net.Receive("marauth.player.chataddtext", function()
    local arguments = net.ReadTable(true)

    chat.AddText(marauth.language:TranslateAll(unpack(arguments)))
end)
