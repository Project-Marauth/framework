if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["crafting.recipe.undefined.name"] = "Undefined Recipe",
    ["crafting.recipe.undefined.description"] = "This is an undefined recipe.",
    ["crafting.workbench.undefined.name"] = "Undefined Workbench",
    ["crafting.workbench.undefined.description"] = "This is an undefined workbench.",
})
