--- Adds a Spectate entry to the scoreboard's right-click menu. The scoreboard already runs `PlayerScoreboardOptions` for exactly this, so no scoreboard code needs to know observer mode exists.
---@realm client

hook.Add("PlayerScoreboardOptions", "marauth.admin.observer.scoreboard", function(client, menu)
    if ( !IsValid(marauth.client) or !IsValid(client) ) then return end
    if ( client == marauth.client ) then return end
    if ( !marauth.admin.observer:IsObserving(marauth.client) ) then return end

    if ( !marauth.client:CanTarget(client) ) then return end

    menu:AddOption(marauth.language:Get("admin.client.observer.spectate"), function()
        net.Start("marauth.observer.spectate")
            net.WriteString(client:SteamID64())
        net.SendToServer()
    end)
end)
