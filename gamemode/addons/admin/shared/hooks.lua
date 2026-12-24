local ADDON = ADDON

--- Gates noclip on a privilege, so a group can be given it without the rest of the admin surface.
---@realm shared
---@param client Player The player attempting to toggle noclip.
---@return boolean True if the player may noclip, false otherwise.
function ADDON:PlayerNoClip(client)
    if ( marauth.ragdoll:IsRagdolled(client) ) then return false end

    return client:HasPrivilege(MARAUTH_PRIV_NOCLIP)
end
