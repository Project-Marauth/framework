---@class marauth.reload
--- Lua refresh orchestration. When a gamemode file changes the engine re-runs the gamemode's entry files and fires `GM:OnReloaded`; this service then re-walks the addon and schema trees inside an incremental reload pass, so only what changed is run again. The server decides what changed from file timestamps. A client cannot (the Lua a server hands it carries no timestamp and cannot be read back), so it asks the server, which answers with the client files that moved since the client last asked; see `sv_reload.lua` and `cl_reload.lua`.
marauth.reload = marauth.reload or {}

-- Editors that save atomically (write temp, then rename, as VS Code does) make GMod's autorefresh fire OnReloaded more than once for a single save, and the engine fires it once per gamemode in the derivation chain on top of that. A burst collapses onto one trailing run; since the walk reflects the files as they are on disk, the single run always sees the final state.
local RELOAD_DEBOUNCE = 0.1

-- Framework source files, which the addon and schema walk never reaches. The engine re-runs them itself on a refresh it noticed; one it missed has to run them by name. Captures the folder under `src/`.
local FRAMEWORK_ROOT = "marauth/gamemode/src/"
local FRAMEWORK_SOURCE = "^marauth/gamemode/src/([^/]+)/"

-- The folders under `src/` whose files run on their own, as `src/boot.lua` walks them. Everything else there is left alone: the boot helpers hold the loader's state, and item bases load with a global primed.
local FRAMEWORK_FOLDERS = { external = true, ui = true, services = true, hooks = true }

-- A service's tier manifest, which is read with a global primed and never run by name.
local MANIFEST_NAME = "boot.lua"

-- A file under a gamemode's own `entities/` folder, which the engine loads rather than the framework: captures the gamemode folder, the kind (`entities`, `weapons`, `effects`) and the class folder or file name.
local ENGINE_UNIT = "^([^/]+)/entities/([^/]+)/([^/]+)"

-- How each kind of engine-loaded unit is primed and registered, mirroring what the engine does when it loads the folder itself. Effects exist on the client only, where their file is `init.lua`.
local ENGINE_KINDS = {
    entities = {
        variable = "ENT",
        clientFile = "cl_init.lua",
        Prime = function(class) return { Folder = "entities/" .. class } end,
        Register = function(unit, class) scripted_ents.Register(unit, class) end,
    },
    weapons = {
        variable = "SWEP",
        clientFile = "cl_init.lua",
        Prime = function(class) return { Folder = "weapons/" .. class, Base = "weapon_base", Primary = {}, Secondary = {} } end,
        Register = function(unit, class) weapons.Register(unit, class) end,
    },
    effects = {
        variable = "EFFECT",
        clientFile = "init.lua",
        bClientOnly = true,
        Prime = function() return {} end,
        Register = function(unit, class) effects.Register(unit, class) end,
    },
}

-- Loads one engine-loaded unit again: primes its global, runs its entry file for this realm and registers the result, which also refreshes every live instance of the class.
local function ReloadEngineUnit(root, kindName, name)
    local kind = ENGINE_KINDS[kindName]
    if ( !kind or ( kind.bClientOnly and SERVER ) ) then return end

    local base = root .. "/entities/" .. kindName .. "/" .. name
    local bSingleFile = string.EndsWith(name, ".lua")
    local class = string.lower(bSingleFile and string.StripExtension(name) or name)
    local entry = base
    local realm = "shared"

    if ( !bSingleFile ) then
        entry = base .. "/" .. ( SERVER and "init.lua" or kind.clientFile )
        realm = SERVER and "server" or "client"

        if ( !marauth.util:FileExists(entry) ) then
            entry = base .. "/shared.lua"
            realm = "shared"
        end
    end

    if ( !marauth.util:FileExists(entry) ) then return end

    local previous = _G[kind.variable]
    _G[kind.variable] = kind.Prime(class)

    marauth.util:Include(entry, realm, true)

    local unit = _G[kind.variable]
    _G[kind.variable] = previous

    if ( istable(unit) ) then
        kind.Register(unit, class)
    end
end

-- Runs the changed files the addon and schema walk does not cover: framework source files, in path order, and each engine-loaded unit with a changed file, once.
local function IncludeLoose(paths)
    table.sort(paths)

    local units = {}

    for i = 1, #paths do
        local path = paths[i]

        if ( string.StartsWith(path, FRAMEWORK_ROOT) ) then
            local folder = string.match(path, FRAMEWORK_SOURCE)

            if ( folder and FRAMEWORK_FOLDERS[folder] and string.GetFileFromFilename(path) != MANIFEST_NAME ) then
                marauth.util:Include(path, nil, true)
            end
        else
            local root, kindName, name = string.match(path, ENGINE_UNIT)
            local key = root and ( root .. "/" .. kindName .. "/" .. name )

            if ( key and !units[key] ) then
                units[key] = true
                ReloadEngineUnit(root, kindName, name)
            end
        end
    end
end

-- The reload sweep itself. Runs the loose files first, since addons build on the framework, then walks the same trees a cold boot walks; the incremental pass opened around it is what keeps unchanged files from being run again.
local function IncludeRealm(loose)
    if ( loose and loose[1] != nil ) then
        IncludeLoose(loose)
    end

    marauth.addon:Include("marauth/gamemode/addons")
    marauth.schema:Initialize()
end

-- Repairs the cross-addon state that a partial reload can leave inconsistent. The toolgun's `shared.lua` runs `SWEP.Tool = {}` every time that weapon registers, so a pass that reloaded the spawnmenu addon blanks the tool table belonging to every *other* addon too - including the ones the pass correctly skipped as unchanged, which will not re-register their modes on their own. `marauth.tool.stored` survives reloads and holds the full set, so one flush after the sweep restores all of them. Running it unconditionally is what lets the spawnmenu and builder addons drop `alwaysReload` and be skipped like anything else.
local function RepairRealm()
    if ( !marauth.tool or !isfunction(marauth.tool.FlushPending) ) then return end

    marauth.tool:FlushPending()
end

-- Runs the addon and schema `OnReloaded` handlers, which `marauth.util:AttachHooks` holds back from the engine event, once per refresh. An error in one is reported rather than allowed to abort the announcement.
local function RunRefreshHandlers()
    local bOk, err = xpcall(hook.Run, debug.traceback, "PostLuaRefresh")
    if ( !bOk ) then
        marauth.util:PrintError("Lua refresh handler failed: " .. tostring(err))
    end
end

-- Announces a finished refresh and restores the LocalPlayer shim on the client.
local function AnnounceRefresh()
    if ( SERVER ) then
        marauth.notifications:Send(nil, "@reload.refreshed.server", MARAUTH_TYPE_ADMIN)
        return
    end

    if ( !marauth.client ) then
        LocalPlayer = function() return marauth.client end
    end

    if ( IsValid(marauth.client) ) then
        marauth.client:Notify("@reload.refreshed.client", MARAUTH_TYPE_ADMIN)
    end
end

--- Re-includes the addons and the schema inside an incremental reload pass, then repairs cross-addon state, runs the deferred addon and schema `OnReloaded` handlers through `PostLuaRefresh`, and announces the refresh. `changed`, when given, is the authoritative set of paths that moved (`{ [path] = true }`) and replaces the timestamp checks; without it, the pass decides from timestamps, which on a client means everything runs again. `loose` names changed files the walk never reaches (framework source, a gamemode's engine-loaded `entities/` folder), which only a refresh the engine did not notice has to run by hand; it defaults to the paths in `changed`.
---@realm shared
---@param changed? table<string, boolean> Set of LUA-relative paths known to have changed.
---@param loose? string[] Changed paths to run by name before the walk.
function marauth.reload:Run(changed, loose)
    local startTime = SysTime()

    if ( !loose and changed and marauth.devload and marauth.devload:IsEnabled() ) then
        loose = table.GetKeys(changed)
    end

    marauth.util:BeginReloadPass(changed)

    local bOk, err = xpcall(IncludeRealm, debug.traceback, loose)
    local stats = marauth.util:EndReloadPass()

    RepairRealm()

    if ( !bOk ) then
        marauth.util:PrintError("Lua refresh failed: " .. tostring(err))
    end

    local totalTime = SysTime() - startTime
    local walkTime = math.max(0, totalTime - stats.includeTime - stats.signatureTime)
    local source = changed and ( table.Count(changed) .. " reported changed" ) or ( stats.signatureCount .. " checked in " .. string.format("%.0fms", stats.signatureTime * 1000) )

    marauth.util:Print(string.format(
        "Lua refresh: %.0fms total | %d file(s) re-included in %.0fms | %s | %.0fms walking | %d skipped",
        totalTime * 1000, stats.included, stats.includeTime * 1000, source, walkTime * 1000, stats.skipped
    ))

    if ( marauth.util:IsRecordingFiles() ) then
        marauth.util:PrintProfileReport(stats)
    end

    RunRefreshHandlers()
    AnnounceRefresh()
end

--- Debounces the post-reload refresh so the walk and the notification each happen once per save, not once per autorefresh event. Called from `GM:OnReloaded`; the realm files decide what `Request` does.
---@realm shared
function marauth.reload:Schedule()
    timer.Create("marauth.reload.debounce", RELOAD_DEBOUNCE, 1, function()
        marauth.reload:Request()
    end)
end

--- Console command: marauth_lua_refresh_full Forgets every recorded change signature and refreshes, so the whole tree is re-included instead of just what changed. The escape hatch for when an incremental reload has left something half-wired. Run it per realm: the client console refreshes client Lua, the server console refreshes server Lua. Admin-gated when a player runs it.
---@realm shared
concommand.Add("marauth_lua_refresh_full", function(client)
    if ( SERVER and marauth.util:IsValidPlayer(client) and !client:HasPrivilege(MARAUTH_PRIV_RELOAD_LUA) ) then return end

    marauth.util:ResetFileTracking()
    marauth.reload:Run()
end)
