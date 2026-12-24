---@class marauth.devload
--- Development hot loading. A client normally runs the gamemode Lua the server packed for it, and a server whose gamemode folders are symlinks often fails to refresh that pack, so an edited file stays stale on the client until the server restarts. With `marauth_devload 1` on the server, a client that has the same gamemode folders on its own disk reads each file from there instead, and the server watches the folders and tells its clients what moved (`services/reload/sv_watch.lua`). Off by default: on a public server it would make every player with a local copy run that copy.
---@field include function The engine's own `include`, kept so the replacement installed while a disk file runs can always be undone.
---@field roots table<string, string|boolean> Server gamemode folder name mapped to the local folder that holds it, or false when there is none.
---@field stack string[] Directories of the disk files currently running, innermost last.
---@field mounted table<string, string> Lua files of addons mounted after the game started, LUA-relative path mapped to the path under `GAME`. See `services/reload/sh_addons.lua`.
---@field bBootedFromDisk boolean True on a client whose first load already read from disk, so it has nothing to catch up on.
marauth.devload = marauth.devload or {}
marauth.devload.include = marauth.devload.include or include
marauth.devload.roots = marauth.devload.roots or {}
marauth.devload.stack = marauth.devload.stack or {}
marauth.devload.mounted = marauth.devload.mounted or {}
marauth.devload.addCSLuaFile = marauth.devload.addCSLuaFile or AddCSLuaFile

-- The switch. Replicated, so only the server can turn disk loading on for its clients.
local enabled = CreateConVar("marauth_devload", "0", SERVER and {FCVAR_REPLICATED, FCVAR_ARCHIVE} or {FCVAR_REPLICATED}, "Development hot loading: clients read gamemode Lua from their own disk and the server pushes every change it sees. Never enable on a public server.")

if ( CLIENT and marauth.devload.bBootedFromDisk == nil ) then
    marauth.devload.bBootedFromDisk = enabled:GetBool()
end

--- True when the server has development hot loading switched on.
---@realm shared
---@return boolean bEnabled
function marauth.devload:IsEnabled()
    return enabled:GetBool()
end

--- True when this realm should read gamemode Lua from disk itself. Only a client ever does: a server's `include` already reads the disk.
---@realm shared
---@return boolean bActive
function marauth.devload:IsActive()
    return CLIENT and enabled:GetBool()
end

--- Finds the local gamemode folder that holds the server's gamemode `root`. The folder may carry another name than the one the server runs it under (a symlinked checkout), so a folder counts when it contains the gamemode's `<root>.txt` manifest.
---@realm client
---@param root string Gamemode folder name as the server knows it.
---@return string|nil folder Local folder name under `gamemodes/`, or nil when this machine has no copy.
function marauth.devload:ResolveRoot(root)
    local cached = self.roots[root]
    if ( cached != nil ) then return cached or nil end

    local manifest = "/" .. root .. ".txt"
    local found = false

    if ( file.Exists("gamemodes/" .. root .. manifest, "MOD") ) then
        found = root
    else
        local _, folders = file.Find("gamemodes/*", "MOD")
        folders = folders or {}

        for i = 1, #folders do
            if ( file.Exists("gamemodes/" .. folders[i] .. manifest, "MOD") ) then
                found = folders[i]
                break
            end
        end
    end

    self.roots[root] = found

    return found or nil
end

--- Translates a LUA-relative path into the path of the same file on this machine: a gamemode file on its disk, or a Lua file of an addon mounted after the game started.
---@realm shared
---@param path string LUA-relative path, e.g. `"marauth/gamemode/src/boot.lua"`.
---@return string|nil diskPath The path to read, or nil when this machine has no copy.
---@return string|nil searchPath The search path `diskPath` is read through: `MOD` for a gamemode file, `GAME` for a mounted addon's.
function marauth.devload:ResolvePath(path)
    local mountedPath = self.mounted[path]
    if ( mountedPath ) then
        return mountedPath, "GAME"
    end

    local root, rest = string.match(path, "^([^/]+)/(.+)$")
    if ( !root ) then return nil end

    local folder = self:ResolveRoot(root)
    if ( !folder ) then return nil end

    return "gamemodes/" .. folder .. "/" .. rest, "MOD"
end

--- True when `path` exists on this machine.
---@realm shared
---@param path string LUA-relative path.
---@return boolean bExists
function marauth.devload:Exists(path)
    local diskPath, searchPath = self:ResolvePath(path)

    return diskPath != nil and file.Exists(diskPath, searchPath)
end

-- Stands in for `AddCSLuaFile` while a mounted addon's file runs on the server. The clients cannot be sent a file this late; each one reads its own mounted copy.
local function SkipAddCSLuaFile()
end

-- Stands in for `include` while a disk file runs, so a file it pulls in (an entity's `cl_init.lua` including its `shared.lua`) comes from disk too. Tries the including file's own directory first, as the engine does, then the path as given, and hands anything this machine has no copy of back to the engine.
local function IncludeFromDisk(name)
    local devload = marauth.devload

    if ( !isstring(name) ) then
        return devload.include(name)
    end

    name = string.gsub(string.gsub(name, "\\", "/"), "^/+", "")

    local directory = devload.stack[#devload.stack]
    if ( directory and devload:Exists(directory .. name) ) then
        return devload:Include(directory .. name)
    end

    if ( devload:Exists(name) ) then
        return devload:Include(name)
    end

    return devload.include(name)
end

--- Runs a gamemode Lua file from this machine's disk in place of the copy the server sent, or a Lua file of an addon mounted after the game started, and returns what the file returned. A file this machine does not have goes through the engine's `include` as usual. A file that fails to compile or errors raises that error, and nothing falls back to the server's copy: that copy is the stale one, and running it would undo the edit before it.
---@realm shared
---@param path string LUA-relative path.
---@return any result Whatever the file returned.
function marauth.devload:Include(path)
    local diskPath, searchPath = self:ResolvePath(path)
    local code = diskPath and file.Read(diskPath, searchPath)

    if ( !isstring(code) ) then
        return self.include(path)
    end

    local chunk = CompileString(code, searchPath == "GAME" and diskPath or ( "gamemodes/" .. path ), false)
    if ( !isfunction(chunk) ) then
        error(tostring(chunk), 0)
    end

    local stack = self.stack
    local depth = #stack

    stack[depth + 1] = string.GetPathFromFilename(path)
    include = IncludeFromDisk

    if ( SERVER ) then
        AddCSLuaFile = SkipAddCSLuaFile
    end

    local bOk, result = pcall(chunk)

    for i = #stack, depth + 1, -1 do
        stack[i] = nil
    end

    if ( depth == 0 ) then
        include = self.include
        AddCSLuaFile = self.addCSLuaFile
    end

    if ( !bOk ) then
        error(tostring(result), 0)
    end

    return result
end
