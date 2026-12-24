-- The recipe, blueprint and workbench registries live here in the highest tier so schema items and configs can register against them while they load. Everything that runs crafting (queues, stations, research, gathering, cooking, repair, production) is the `crafting` addon.
SYSTEM.tier = "highest"

marauth.crafting = marauth.crafting or {}
marauth.crafting.workbenches = marauth.crafting.workbenches or {}
marauth.crafting.recipes = marauth.crafting.recipes or {}

marauth.crafting.meta_recipe = marauth.crafting.meta_recipe or {}
marauth.crafting.meta_workbench = marauth.crafting.meta_workbench or {}

function marauth.crafting:NewRecipe()
    return setmetatable({}, {
        __index = marauth.crafting.meta_recipe
    })
end

function marauth.crafting:NewWorkbench()
    return setmetatable({}, {
        __index = marauth.crafting.meta_workbench
    })
end
