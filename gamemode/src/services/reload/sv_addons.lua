---@class marauth.devload
--- Server half of hot loading an addon: the console command, and telling the clients.
marauth.devload = marauth.devload or {}
marauth.devload.addons = marauth.devload.addons or {}

--- Loads a Workshop addon on the server and has every client load it too. Remembered for the session, so a player who joins later loads it as well.
---@realm server
---@param id string Workshop id.
---@param callback? fun(bLoaded: boolean, detail: number|string)
function marauth.devload:HotLoadAddon(id, callback)
    self:LoadAddon(id, function(bLoaded, detail)
        if ( bLoaded ) then
            if ( !table.HasValue(self.addons, id) ) then
                self.addons[#self.addons + 1] = id
            end

            local ids = { id }

            net.Start("marauth.devload.addons")
                net.WriteUInt(#ids, 16)
                for i = 1, #ids do
                    net.WriteString(ids[i])
                end
            net.Broadcast()
        end

        if ( callback ) then
            callback(bLoaded, detail)
        end
    end)
end

net.Receive("marauth.devload.addons", function(len, client)
    if ( !marauth.devload:IsEnabled() or marauth.devload.addons[1] == nil ) then return end

    net.Start("marauth.devload.addons")
        net.WriteUInt(#marauth.devload.addons, 16)
        for i = 1, #marauth.devload.addons do
            net.WriteString(marauth.devload.addons[i])
        end
    net.Send(client)
end)

--- Console command: marauth_devload_addon <workshop id> Mounts an addon and runs its autorun Lua on the server and every client, without a restart. Needs `marauth_devload 1` and the addon's file at `garrysmod/data/devload/<workshop id>.gma` on the server; admin-gated when a player runs it.
---@realm server
concommand.Add("marauth_devload_addon", function(client, command, arguments)
    if ( marauth.util:IsValidPlayer(client) and !client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA) ) then return end

    if ( !marauth.devload:IsEnabled() ) then
        marauth.util:PrintWarning("marauth_devload_addon needs marauth_devload 1.")
        return
    end

    local id = tostring(arguments[1] or "")

    marauth.devload:HotLoadAddon(id, function(bLoaded, detail)
        if ( bLoaded ) then
            marauth.util:PrintSuccess("Hot loaded addon " .. id .. ": " .. detail .. " file(s) mounted.")
        else
            marauth.util:PrintWarning("Could not hot load addon " .. id .. ": " .. tostring(detail) .. ".")
        end
    end)
end)

--- Runs a loose Lua file of a folder addon in the realms its name puts it in: on the server from its disk, and on every client from theirs.
---@realm server
---@param path string Path relative to the game folder.
---@return boolean bRan
---@return string detail Where it ran, or why it did not.
function marauth.devload:HotLoadFile(path)
    local name = self:GetLooseName(path)
    if ( !name ) then return false, "not a Lua file under an addon's lua/ folder" end

    local bServer, bClient = self:GetLooseRealms(name)

    if ( bServer ) then
        local bRan, reason = self:RunLooseFile(path)
        if ( !bRan ) then return false, reason end
    end

    if ( bClient ) then
        net.Start("marauth.devload.file")
            net.WriteString(path)
        net.Broadcast()
    end

    return true, ( bServer and bClient ) and "server and clients" or ( bServer and "server" or "clients" )
end

--- Console command: marauth_devload_file <path> Runs a Lua file of a folder addon again without a restart, e.g. `addons/tools/lua/tools/client/cl_menu.lua`. The file's name decides the realm: `client/` or `cl_` runs on every client from its own disk, `server/` or `sv_` on the server, anything else on both. Needs `marauth_devload 1`; admin-gated when a player runs it.
---@realm server
concommand.Add("marauth_devload_file", function(client, command, arguments, argumentString)
    if ( marauth.util:IsValidPlayer(client) and !client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA) ) then return end

    if ( !marauth.devload:IsEnabled() ) then
        marauth.util:PrintWarning("marauth_devload_file needs marauth_devload 1.")
        return
    end

    local path = string.Trim(string.Trim(argumentString or ""), "\"")
    local bRan, detail = marauth.devload:HotLoadFile(path)

    if ( bRan ) then
        marauth.util:PrintSuccess("Hot loaded " .. path .. " on " .. detail .. ".")
    else
        marauth.util:PrintWarning("Could not hot load " .. path .. ": " .. tostring(detail) .. ".")
    end
end)
