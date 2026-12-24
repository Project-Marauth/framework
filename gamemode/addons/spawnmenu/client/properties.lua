if ( !istable(properties) or !isfunction(properties.OpenEntityMenu) ) then return end

--- The stock entity menu, kept across reloads so the wrapper below never wraps itself.
marauth.spawnmenu.baseOpenEntityMenu = marauth.spawnmenu.baseOpenEntityMenu or properties.OpenEntityMenu

local baseOpenEntityMenu = marauth.spawnmenu.baseOpenEntityMenu

--- Opens the right click menu for an entity only when at least one property offers itself for it. The context menu opens for everyone, and most players hold no property privilege, so without this check their right clicks would raise an empty menu.
---@realm client
---@param entity Entity The entity that was right clicked.
---@param trace table The trace that found it.
function properties.OpenEntityMenu(entity, trace)
    local client = LocalPlayer()

    for _, property in pairs(properties.List) do
        if ( !property.Filter ) then continue end
        if ( !property:Filter(entity, client) ) then continue end

        return baseOpenEntityMenu(entity, trace)
    end
end
