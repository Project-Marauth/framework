local ADDON = ADDON

ADDON.name = "Zones"
ADDON.description = "Live Build Mode zones with geometry, tracking, and visual draft editing."
ADDON.author = "riggs9162"
ADDON.autoload = false

marauth.zone = marauth.zone or {}

for _, method in ipairs({ "ClearTriggers", "SpawnTriggers", "RebuildTriggers", "OnTriggerEnter", "OnTriggerExit", "SetEnabled", "_rebuildCaches", "_serializeZone", "_serializeAll" }) do
    marauth.zone[method] = nil
end

if ( CLIENT ) then
    hook.Remove("PostDrawTranslucentRenderables", "marauth.zone.debug")
    hook.Remove("PostDrawTranslucentRenderables", "marauth.zone.tool.preview")

    for _, command in ipairs({ "create", "addbox", "corner", "cancel", "here", "delete", "toggle", "setpriority", "setthreat", "rename", "save", "reload", "list" }) do
        concommand.Remove("marauth_zone_" .. command)
    end

    if ( marauth.debug and marauth.debug.UnregisterSection ) then
        marauth.debug:UnregisterSection("zone.tool")
        marauth.debug:UnregisterSection("zone")
    end
end
