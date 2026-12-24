local ADDON = ADDON

--- Tells an unlinked player that linking Discord unlocks more character slots, in place of the plain "slots are full" sentence. Returns nothing when the limit is not theirs to lift.
---@realm shared
---@param client Player
---@return string|nil message
function ADDON:GetCharacterSlotsFullMessage(client)
    if ( !marauth.accountLink:IsRestricted(client) ) then return end
    if ( !marauth.accountLink:LowersCharacterLimit() ) then return end

    return marauth.accountLink:GetSlotsMessage()
end
