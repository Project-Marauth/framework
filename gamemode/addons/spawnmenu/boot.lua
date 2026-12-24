local ADDON = ADDON

ADDON.name = "Spawnmenu"
ADDON.description = "Sandbox-style spawnmenu, toolgun, and admin-gated spawn commands. Regular users cannot open the spawnmenu or use spawn commands."
ADDON.author = "riggs9162"

---@class marauth.spawnmenu
--- Spawnmenu, toolgun, and admin-gated spawn command addon table.
marauth.spawnmenu = marauth.spawnmenu or {}

--- Restores addon tools and loads mounted addon tools after the toolgun has registered.
---@realm shared
function ADDON:OnLoaded()
    if ( !marauth.tool or !isfunction(marauth.tool.FlushPending) ) then return end

    marauth.tool:FlushPending()
    marauth.spawnmenu:LoadAddonTools()
end
