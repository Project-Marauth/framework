---@class marauth.devload
--- Loading an addon while the game runs, for a development server (`marauth_devload 1`). An addon added to the collection or dropped on the disk is normally only mounted by a restart. `marauth_devload_addon <workshop id>` on the server mounts its `.gma`, runs its autorun Lua and tells every client to do the same from its own copy. Only autorun Lua is run: an addon that ships scripted entities or weapons as folders still needs a restart for those. A dedicated server cannot download from the Workshop while it runs, so its copy is read from `data/devload/<workshop id>.gma`; a client downloads its own, which is instant for an addon it is subscribed to.
---@field addons string[] Workshop ids loaded this session, in order, so a player who joins later loads them too.
marauth.devload = marauth.devload or {}
marauth.devload.addons = marauth.devload.addons or {}

-- Where a server looks for an addon's file, relative to the game folder.
local SERVER_PATH = "data/devload/%s.gma"

-- The folders of autorun Lua each realm runs, in the engine's order: shared first, then its own.
local AUTORUN_FOLDERS = SERVER and { "lua/autorun/", "lua/autorun/server/" } or { "lua/autorun/", "lua/autorun/client/" }

--- Mounts an addon's `.gma` and runs its autorun Lua for this realm.
---@realm shared
---@param path string The `.gma`, relative to the game folder.
---@return boolean bLoaded
---@return number|string detail How many files it mounted, or why it failed.
function marauth.devload:MountAddon(path)
    local bMounted, files = game.MountGMA(path)
    if ( !bMounted or !istable(files) ) then
        return false, "the game refused to mount " .. path
    end

    table.sort(files)

    for i = 1, #files do
        local name = files[i]
        if ( string.StartsWith(name, "lua/") and string.EndsWith(name, ".lua") ) then
            self.mounted[string.sub(name, 5)] = name
        end
    end

    for i = 1, #AUTORUN_FOLDERS do
        local folder = AUTORUN_FOLDERS[i]

        for j = 1, #files do
            local name = files[j]
            if ( string.StartsWith(name, folder) and !string.find(name, "/", #folder + 1, true) and string.EndsWith(name, ".lua") ) then
                local bOk, err = xpcall(self.Include, debug.traceback, self, string.sub(name, 5))
                if ( !bOk ) then
                    marauth.util:PrintError("Hot loaded addon file failed: " .. name .. " - " .. tostring(err))
                end
            end
        end
    end

    return true, #files
end

--- Loads a Workshop addon while the game runs. A server reads `data/devload/<id>.gma`; a client downloads its own copy first.
---@realm shared
---@param id string Workshop id.
---@param callback? fun(bLoaded: boolean, detail: number|string) Told how it went.
function marauth.devload:LoadAddon(id, callback)
    callback = callback or function() end

    if ( !isstring(id) or !string.match(id, "^%d+$") ) then
        callback(false, "that is not a Workshop id")
        return
    end

    if ( SERVER ) then
        local path = string.format(SERVER_PATH, id)
        if ( !file.Exists(path, "GAME") ) then
            callback(false, "put the addon's file at garrysmod/" .. path .. " first")
            return
        end

        callback(self:MountAddon(path))

        return
    end

    steamworks.DownloadUGC(id, function(path)
        if ( !isstring(path) ) then
            callback(false, "the Workshop download failed")
            return
        end

        callback(marauth.devload:MountAddon(path))
    end)
end

-- The folder inside an addon that holds its Lua, and the game folder's own.
local LUA_FOLDER = "/lua/"
local ROOT_LUA_FOLDER = "lua/"

--- Splits the path of a loose Lua file into the part the engine knows it by. `addons/tools/lua/tools/client/cl_menu.lua` is `tools/client/cl_menu.lua`.
---@realm shared
---@param path string Path relative to the game folder.
---@return string|nil name LUA-relative path, or nil when `path` is not a Lua file under an addon's `lua/` folder or the game's own.
function marauth.devload:GetLooseName(path)
    if ( !isstring(path) or string.find(path, "..", 1, true) or !string.EndsWith(path, ".lua") ) then return nil end

    path = string.gsub(path, "\\", "/")

    if ( string.StartsWith(path, ROOT_LUA_FOLDER) ) then
        return string.sub(path, #ROOT_LUA_FOLDER + 1)
    end

    if ( !string.StartsWith(path, "addons/") ) then return nil end

    local _, finish = string.find(path, LUA_FOLDER, 1, true)
    if ( !finish or finish >= #path ) then return nil end

    return string.sub(path, finish + 1)
end

--- Returns which realms a loose Lua file belongs to, read off its name the way the engine's own conventions name it: a `client/` folder or a `cl_` prefix is the client's, a `server/` folder or an `sv_` prefix the server's, anything else both.
---@realm shared
---@param name string LUA-relative path.
---@return boolean bServer
---@return boolean bClient
function marauth.devload:GetLooseRealms(name)
    local fileName = string.GetFileFromFilename(name)
    local bClient = string.find(name, "/client/", 1, true) != nil or string.StartsWith(name, "client/") or string.StartsWith(fileName, "cl_")
    local bServer = string.find(name, "/server/", 1, true) != nil or string.StartsWith(name, "server/") or string.StartsWith(fileName, "sv_")

    if ( bClient == bServer ) then return true, true end

    return bServer, bClient
end

--- Runs a loose Lua file of a folder addon from this machine's disk, for an addon outside the gamemode that the file watcher does not cover. A file it includes is read from disk only when it was run this way before; anything else comes from the engine.
---@realm shared
---@param path string Path relative to the game folder, e.g. `addons/tools/lua/tools/client/cl_menu.lua`.
---@return boolean bRan
---@return string|nil reason Why it did not run.
function marauth.devload:RunLooseFile(path)
    local name = self:GetLooseName(path)
    if ( !name ) then return false, "not a Lua file under an addon's lua/ folder" end

    path = string.gsub(path, "\\", "/")

    if ( !file.Exists(path, "GAME") ) then return false, "no such file on this machine" end

    self.mounted[name] = path

    local bOk, err = xpcall(self.Include, debug.traceback, self, name)
    if ( !bOk ) then return false, tostring(err) end

    return true
end
