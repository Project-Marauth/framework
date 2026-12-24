marauth.util = marauth.util or {}

-- The optional native accelerator (`garrysmod/lua/bin/gmsv_marauth_<platform>.dll`, built from `tools/native`). It is loaded before anything else so every include after it benefits: it moves the gamemodes folder to the front of the server's Lua search path, which turns each include and AddCSLuaFile from a probe of every mounted addon into a single lookup, and it gives the reload pass a native directory scan. Without it the framework boots exactly as before.
local nativeLuaPath = CreateConVar("marauth_native_lua_path", "1", {FCVAR_ARCHIVE}, "With gmsv_marauth installed, move the gamemodes folder to the front of the server's Lua search path at boot. Takes effect on the next start.")
local nativeStatus = nil

if ( SERVER and !marauth.native and util.IsBinaryModuleInstalled("marauth") ) then
    local bLoaded, loadError = pcall(require, "marauth")
    nativeStatus = bLoaded and "loaded" or ( "failed to load: " .. tostring(loadError) )
end

if ( SERVER and marauth.native and nativeLuaPath:GetBool() and !marauth.native.bLuaPathPrioritized ) then
    local bMoved, detail = marauth.native.PrioritizeGamemodeLua()
    marauth.native.bLuaPathPrioritized = bMoved == true
    nativeStatus = ( nativeStatus or "loaded" ) .. ( bMoved and ", Lua search path prioritised (" or ", Lua search path left alone (" ) .. tostring(detail) .. ")"
end

local basePath = ""

local files = {
    "sh_profile.lua",
    "sh_file.lua",
    "sh_devload.lua",
    "sh_print.lua",
    "sh_language.lua",
    "sh_precache.lua",
    "sh_validation.lua",
    "sh_json.lua",
    "sh_hooks.lua",
    "sh_player.lua",
    "sh_registry.lua",
    "sh_time.lua",
    "sh_other.lua",
    "sh_volume.lua",
    "sh_aim.lua",
    "sh_version.lua",
}

for _, v in ipairs(files) do
    if ( SERVER ) then
        AddCSLuaFile(basePath .. v)
    end

    include(basePath .. v)
end

if ( nativeStatus ) then
    marauth.util:Print("Native module " .. nativeStatus .. ".")
end
