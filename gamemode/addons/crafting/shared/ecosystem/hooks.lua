--- Installs salvage actions through the public registration lifecycle.
---@param definition table
hook.Add("OnItemRegistered", "marauth.crafting.ecosystem.OnItemRegistered", function(definition)
    marauth.breakdown:Apply(definition)
    marauth.crafting.cooking:ApplyCookware(definition)
end)

--- Refreshes schema-owned item declarations after schema loading.
hook.Add("OnSchemaLoaded", "marauth.crafting.ecosystem.OnSchemaLoaded", function()
    marauth.breakdown:Refresh()
end)
