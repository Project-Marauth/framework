local ADDON = ADDON

--- Puts **Market** back on `base_item` whenever it is registered anew, which a Lua refresh of the item service does.
---@realm shared
---@param definition table Registered item definition.
function ADDON:OnItemRegistered(definition)
    if ( istable(definition) and definition.id == "base_item" ) then
        marauth.marketing:InstallItemAction()
    end
end

--- Registers the listing actions again once the schema has loaded, in case the entity menu arrived with it.
---@realm shared
function ADDON:OnSchemaLoaded()
    marauth.marketing:RegisterActions()
end
