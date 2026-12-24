---@class marauth.addon
--- Addon management: discovers, loads and looks up addons. A single-file addon is a `.lua` file at the root of the discovery path. A directory addon is a folder holding a `boot.lua`, laid out like a Source tree: `shared/`, `server/` and `client/` decide the realm of everything beneath them, the way `game/shared`, `game/server` and `game/client` do, so files inside them carry no `sh_`/`sv_`/`cl_` prefix.
---@field stored table<string, table> Loaded addons keyed by uniqueID.
marauth.addon = marauth.addon or {}
marauth.addon.stored = marauth.addon.stored or {}

-- Realm folders of a directory addon, in load order. Shared comes first because the realm halves extend what it declares.
local REALM_FOLDERS = { "shared", "server", "client" }

-- The one folder inside a realm folder that loads ahead of its siblings. Panels and drawing kits are what an addon's feature folders build on, so `client/vgui/` runs straight after the realm folder's own files and before every other subfolder.
local PRIORITY_FOLDER = "vgui"

-- Top-level names the catch-all sweep leaves alone when `ADDON.autoload` is on. The realm folders are loaded by the realm sweep, the rest by their own registries (factions, classes, items, the entity loader).
local AUTOLOAD_RESERVED = {
    ["shared"]   = true,
    ["server"]   = true,
    ["client"]   = true,
    ["factions"] = true,
    ["classes"]  = true,
    ["ranks"]    = true,
    ["items"]    = true,
    ["entities"] = true,
    ["boot.lua"] = true,
}

local LUA_EXTENSION = ".lua"

-- The directory addon whose realm folders are being swept, or nil: `{ root, realm, included }`. `included` is the set of files already run in this load, which is what lets `marauth.addon:Require` pull a file forward without it running a second time when the sweep reaches it.
local loading = nil

-- Resolves the scope of addons under `path` based on whether the path lives under the framework's own addons tree.
local function deriveScope(path)
    return string.StartsWith(path, "marauth/") and "framework" or "schema"
end

-- Strips the realm prefix from a single-file addon's filename.
local function deriveAddonName(fileName)
    local addonName = string.StripExtension(fileName)
    local prefix = string.sub(addonName, 1, 3)
    if ( prefix == "sh_" or prefix == "cl_" or prefix == "sv_" ) then
        addonName = string.sub(addonName, 4)
    end

    return addonName
end

-- Runs one file of the addon being loaded in the realm its folder names, once per load.
local function includeRealmFile(path, realm)
    if ( loading.included[path] ) then return end

    loading.included[path] = true
    marauth.util:Include(path, realm)
end

-- Runs every `.lua` file under a realm folder: the folder's own files alphabetically, then `vgui/` when `bRoot` is set, then the remaining subfolders alphabetically, each depth-first.
local function includeRealmDirectory(directory, realm, bRoot)
    local files, directories = marauth.util:FindCached(directory .. "*")

    table.sort(files)
    table.sort(directories)

    for i = 1, #files do
        local fileName = files[i]
        if ( string.EndsWith(fileName, LUA_EXTENSION) ) then
            includeRealmFile(directory .. fileName, realm)
        end
    end

    if ( bRoot and marauth.util:IsDirectory(directory .. PRIORITY_FOLDER) ) then
        includeRealmDirectory(directory .. PRIORITY_FOLDER .. "/", realm, false)
    end

    for i = 1, #directories do
        local dirName = directories[i]
        if ( !bRoot or dirName != PRIORITY_FOLDER ) then
            includeRealmDirectory(directory .. dirName .. "/", realm, false)
        end
    end
end

-- Sweeps the realm folders of the addon at `addonRoot`. The server walks `client/` to hand its files to clients; a client has no use for `server/` and skips it.
local function includeRealmFolders(addonRoot)
    local previous = loading
    loading = { root = addonRoot .. "/", included = {} }

    for i = 1, #REALM_FOLDERS do
        local realm = REALM_FOLDERS[i]
        if ( SERVER or realm != "server" ) then
            loading.realm = realm
            includeRealmDirectory(loading.root .. realm .. "/", realm, true)
        end
    end

    loading = previous
end

--- Attaches every function-valued member of `addon` as an engine hook.
---@realm shared
---@param addon table The addon table whose functions become hooks.
function marauth.addon:AttachHooks(addon)
    marauth.util:AttachHooks(addon, "addon", self.stored)
end

--- Runs a sibling file of the addon being loaded ahead of its alphabetical turn, the way an `#include` pulls a header in. Files in a realm folder load alphabetically, so a file that needs another one to have run first says so on its first line: `marauth.addon:Require("zone")`. `name` is the file's path inside the realm folder without the extension (`"zone"`, `"effects/hook"`); it is looked up beside the calling file first and in `shared/` second. Each file still runs once per load. Does nothing outside an addon load.
---@realm shared
---@param name string Path of the file inside its realm folder, without `.lua`.
---@return boolean bResolved True when the file was found, or when no addon is loading.
function marauth.addon:Require(name)
    local state = loading
    if ( !state ) then return true end

    if ( !isstring(name) or name == "" ) then
        marauth.util:PrintWarning("Addon Require: invalid file name provided.")
        return false
    end

    local path = state.root .. state.realm .. "/" .. name .. LUA_EXTENSION
    if ( marauth.util:FileExists(path) ) then
        includeRealmFile(path, state.realm)
        return true
    end

    path = state.root .. "shared/" .. name .. LUA_EXTENSION
    if ( marauth.util:FileExists(path) ) then
        includeRealmFile(path, "shared")
        return true
    end

    marauth.util:PrintWarning("Addon Require: \"" .. name .. "\" was not found in " .. state.root .. state.realm .. "/ or " .. state.root .. "shared/.")

    return false
end

-- Loads a single-file addon under `path/<fileName>`.
local function loadFileAddon(self, path, fileName)
    local addonName = deriveAddonName(fileName)
    local scope = deriveScope(path)

    local loaded = self.stored[addonName]
    if ( loaded and !loaded.alwaysReload and marauth.util:IsFileUnchanged(path .. "/" .. fileName) ) then
        return
    end

    if ( self.stored[addonName] ) then
        ADDON = self.stored[addonName]
        marauth.util:PrintDebug("Reloading addon \"" .. tostring(ADDON.name) .. "\" from file: " .. fileName)
    else
        ADDON = ADDON or { uniqueID = addonName, scope = scope, folder = addonName }
    end

    marauth.util:Include(path .. "/" .. fileName)
    self.stored[addonName] = ADDON

    if ( isfunction(ADDON.OnLoaded) ) then
        ADDON:OnLoaded()
    end

    self:AttachHooks(self.stored[addonName])
    hook.Run("OnAddonLoaded", self.stored[addonName])

    marauth.util:PrintDebug("Addon \"" .. tostring(ADDON.name) .. "\" initialized successfully.")
    ADDON = nil
end

-- Loads a directory addon: `boot.lua`, the realm folders, the catch-all sweep, then the content registries. Returns false if the boot file aborted. The forced-include scope closes before the registries on purpose. It exists to protect the `ADDON` prime/run cycle: the table was re-primed from a blank template, so every file that fills it back in has to run. The registry loaders own a different unit each (one item, one faction, one entity folder) and open their own forced scope around their own prime/run/register cycle, so leaving the addon's scope open across them would only suppress their change detection and make a one-line edit anywhere in an addon re-register everything it declares.
local function loadDirectoryAddon(self, path, dirName)
    local addonRoot = path .. "/" .. dirName

    local loaded = self.stored[dirName]
    if ( loaded and !loaded.alwaysReload and marauth.util:IsDirectoryUnchanged(addonRoot) ) then
        return true
    end

    local bootFile = addonRoot .. "/boot.lua"
    if ( !marauth.util:FileExists(bootFile) ) then return false end

    if ( string.sub(dirName, 1, 1) == "_" ) then
        marauth.util:PrintDebug("Skipping deprecated addon directory: " .. dirName)
        return false
    end

    marauth.util:PushForcedIncludes()

    local scope = deriveScope(path)

    if ( self.stored[dirName] ) then
        ADDON = self.stored[dirName]
        marauth.util:PrintDebug("Reloading addon \"" .. tostring(ADDON.name) .. "\" from directory: " .. dirName)
    else
        ADDON = ADDON or { uniqueID = dirName, scope = scope, folder = dirName }
    end

    local shouldLoad = marauth.util:Include(bootFile, "shared")
    if ( shouldLoad == false ) then
        marauth.util:PrintDebug("Addon \"" .. tostring(ADDON.name) .. "\" returned false on boot, skipping load.")
        marauth.util:PopForcedIncludes()
        ADDON = nil
        return false
    end

    if ( ADDON.uniqueID != dirName ) then
        marauth.util:PrintWarning("Addon \"" .. dirName .. "\" set uniqueID \"" .. tostring(ADDON.uniqueID) .. "\"; the folder name is used instead.")
        ADDON.uniqueID = dirName
    end

    includeRealmFolders(addonRoot)

    if ( ADDON.autoload != false ) then
        marauth.util:IncludeDirectory(addonRoot, true, AUTOLOAD_RESERVED)
    end

    marauth.util:PopForcedIncludes()

    marauth.faction:Include(addonRoot .. "/factions")
    marauth.class:Include(addonRoot .. "/classes")
    marauth.item:Include(addonRoot .. "/items")
    marauth.util:LoadEntities(addonRoot .. "/entities")

    marauth.util:PrintDebug("Addon \"" .. tostring(ADDON.name) .. "\" initialized successfully.")
    self.stored[dirName] = ADDON

    if ( isfunction(ADDON.OnLoaded) ) then
        ADDON:OnLoaded()
    end

    self:AttachHooks(self.stored[dirName])
    hook.Run("OnAddonLoaded", self.stored[dirName])
    marauth.util:SignDirectory(addonRoot)

    ADDON = nil

    return true
end

--- Walks `path` and loads every single-file and directory addon found. Single-file addons are `<name>.lua` at the root; directory addons are folders containing a `boot.lua`. Names prefixed with `_` are skipped. Fires `OnAddonLoaded(addon)` after each addon finishes loading, on boot and on reload.
---@realm shared
---@param path string The directory path to search for addons.
function marauth.addon:Include(path)
    local files, directories = marauth.util:FindCached(path .. "/*")

    if ( files[1] != nil ) then
        for i = 1, #files do
            local fileName = files[i]
            local addonName = string.StripExtension(fileName)

            if ( string.sub(addonName, 1, 1) == "_" ) then
                marauth.util:PrintDebug("Skipping deprecated addon file: " .. fileName)
                continue
            end

            loadFileAddon(self, path, fileName)
        end
    end

    if ( directories[1] != nil ) then
        for i = 1, #directories do
            loadDirectoryAddon(self, path, directories[i])
        end
    end

    if ( files[1] == nil and directories[1] == nil ) then
        marauth.util:PrintDebug("No addons found in path: " .. path)
    end
end

--- Get a loaded addon by its unique identifier.
---@realm shared
---@param name string The addon's uniqueID.
---@return table|nil addon The loaded addon table, or nil if not found.
function marauth.addon:Get(name)
    if ( !name or name == "" ) then return nil end

    local addon = self.stored[name]
    if ( !addon ) then
        marauth.util:PrintError("Addon \"" .. tostring(name) .. "\" not found.")
        return nil
    end

    return addon
end

--- Returns every loaded addon keyed by uniqueID.
---@realm shared
---@return table<string, table> addons Every loaded addon keyed by uniqueID.
function marauth.addon:GetAll()
    return self.stored
end

--- Returns loaded addons filtered by scope (`"framework"` or `"schema"`).
---@realm shared
---@param scope string The scope to filter by, either `"framework"` or `"schema"`.
---@return table<string, table> addons Loaded addons in the given scope, keyed by uniqueID.
function marauth.addon:GetByScope(scope)
    local addons = {}
    if ( !isstring(scope) or scope == "" ) then return addons end

    for key, value in pairs(self.stored) do
        if ( istable(value) and value.scope == scope ) then
            addons[key] = value
        end
    end

    return addons
end

--- True if an addon with the given uniqueID has been loaded.
---@realm shared
---@param name string The addon's uniqueID.
---@return boolean bLoaded True if the addon has been loaded.
function marauth.addon:IsLoaded(name)
    if ( !name or name == "" ) then return false end

    return self.stored[name] != nil
end
