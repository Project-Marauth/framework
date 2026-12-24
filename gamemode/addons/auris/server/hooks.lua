local ADDON = ADDON

--- Final wire-up after every addon file has been included. Re-subscribes from a clean slate so hot reloads don't double-register.
---@realm server
function ADDON:OnSchemaLoaded()
    marauth.auris:UnsubscribeAll()
    marauth.auris.logger:Register()
    marauth.auris.discord:Register()
end

--- Drop the logger's per-player rate-limit entry on disconnect.
---@realm server
---@param client Player The disconnecting player.
function ADDON:PlayerDisconnected(client)
    marauth.auris.logger:Cleanup(client)
end
