local ADDON = ADDON

--- Loads shared gameplay effect adapters while leaving addon attribution files out of autoload.
---@realm client
function ADDON:OnLoaded()
    marauth.util:IncludeDirectory("marauth/gamemode/addons/zones/effects", true)
end

--- Mirrors Parallax memberships locally without applying server-authoritative effects.
---@realm client
function ADDON:Think()
    marauth.zone:TickClientTracking()
end

--- Request a zone registry sync from the server if the local registry is still empty.
---@realm client
function ADDON:PlayerReady()
    timer.Simple(2, function()
        if ( !next(marauth.zone.byID) ) then
            net.Start("marauth.zone.requestSync")
            net.SendToServer()
        end
    end)
end

--- Clear cached zone UI state after a map cleanup.
---@realm client
function ADDON:PostCleanupMap()
    if ( marauth.zone.ui ) then
        marauth.zone.ui:Clear()
    end
end

--- Clear cached zone UI state on shutdown.
---@realm client
function ADDON:ShutDown()
    if ( marauth.zone.ui ) then
        marauth.zone.ui:Clear()
    end
end
