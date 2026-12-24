local ADDON = ADDON

--- Shows the detainee on the inventory tab's character side while their belongings are open.
---@realm client
---@return table|nil subject
function ADDON:GetInventoryTabSubject()
    return marauth.frisk:GetSubject()
end

--- Keeps the weapon column shut while the local player is restrained, since nothing but bare hands can be drawn.
---@realm client
---@return boolean|nil bDraw
function ADDON:ShouldDrawWeaponSelect()
    if ( marauth.frisk:IsRestrained(marauth.client) ) then return false end
end
