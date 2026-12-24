local ADDON = ADDON

--- A search ends with the storage session it opened.
---@realm server
---@param client Player Player whose session closed.
---@param record table|nil Record they had open.
function ADDON:OnStorageClosed(client, record)
    if ( !istable(record) or record:GetType() != MARAUTH_FRISK_STORAGE_TYPE ) then return end

    marauth.frisk:EndSearch(client, record:GetID())
end

--- Ends the leaver's own search and every search going through them.
---@realm server
---@param client Player Disconnecting player.
function ADDON:PlayerDisconnected(client)
    marauth.frisk:EndSearchesOf(client)
    marauth.frisk:EndSearch(client:SteamID64())
end
