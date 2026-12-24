-- Materials made from icon paths, one per path, so a faction drawn every frame does not look its icon up every frame.
local materials = {}

--- Returns a faction's icon as a material, whether the faction set `FACTION.icon` to a material or to a path such as `"icon16/shield.png"`. Returns nil when the faction has no icon, so each caller picks its own fallback.
---@realm client
---@param faction table|nil Faction definition.
---@return IMaterial|nil
function marauth.faction:GetIconMaterial(faction)
    if ( !istable(faction) ) then return nil end

    local icon = faction.icon
    if ( type(icon) == "IMaterial" ) then return icon end
    if ( !isstring(icon) or icon == "" ) then return nil end

    materials[icon] = materials[icon] or Material(icon, "smooth mips")

    return materials[icon]
end
