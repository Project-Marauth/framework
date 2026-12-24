local ADDON = ADDON

--- Cleans up any director state tied to a player when they disconnect.
---@realm server
---@param client Player The disconnecting player.
function ADDON:PlayerDisconnected(client)
    marauth.director:HandleDisconnect(client)
end

--- Console command: marauth_director_play <id> [self|broadcast|<steamID64>] Authoring/test helper. Admin-gated.
---@realm server
concommand.Add("marauth_director_play", function(client, _, args)
    if ( !marauth.util:IsValidPlayer(client) ) then
        local id = args[1]
        if ( !isstring(id) ) then return end

        marauth.director:Play(nil, id)
        return
    end

    if ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_DIRECTOR) ) then return end

    local id = args[1]
    if ( !isstring(id) or id == "" ) then
        client:PrintMessage(HUD_PRINTCONSOLE, "Usage: marauth_director_play <id> [self|broadcast|<steamID64>]")
        return
    end

    local where = args[2] or "broadcast"
    if ( where == "self" ) then
        marauth.director:Play(client, id, client)
    elseif ( where == "broadcast" ) then
        marauth.director:Play(nil, id, client)
    else
        local target = nil
        for _, ply in player.Iterator() do
            if ( ply:SteamID64() == where ) then
                target = ply
                break
            end
        end

        if ( IsValid(target) ) then
            marauth.director:Play(target, id, client)
        else
            client:PrintMessage(HUD_PRINTCONSOLE, "Could not find player with SteamID64 '" .. where .. "'")
        end
    end
end)

--- Console command: marauth_director_stop [self|broadcast|<steamID64>] Stops the active cutscene for a target. Admin-gated.
---@realm server
concommand.Add("marauth_director_stop", function(client, _, args)
    if ( marauth.util:IsValidPlayer(client) and ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_DIRECTOR) ) ) then return end

    local where = args[1] or "broadcast"
    if ( where == "self" and marauth.util:IsValidPlayer(client) ) then
        marauth.director:Stop(client)
    elseif ( where == "broadcast" ) then
        marauth.director:Stop(nil)
    else
        for _, ply in player.Iterator() do
            if ( ply:SteamID64() == where ) then
                marauth.director:Stop(ply)
                return
            end
        end
    end
end)

--- Console command: marauth_director_reload Reloads all cutscene definitions from disk. Admin-gated.
---@realm server
concommand.Add("marauth_director_reload", function(client)
    if ( marauth.util:IsValidPlayer(client) and ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_DIRECTOR) ) ) then return end

    marauth.director:LoadAll()
end)
