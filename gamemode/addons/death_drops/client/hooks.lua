local ADDON = ADDON

--- Shows the person on the ground on the inventory tab's character side while their belongings are open.
---@realm client
---@return table|nil subject
function ADDON:GetInventoryTabSubject()
    return marauth.deathDrops:GetSubject()
end
