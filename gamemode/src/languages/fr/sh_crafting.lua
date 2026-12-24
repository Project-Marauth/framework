if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["crafting.recipe.undefined.name"] = "Recette non définie",
    ["crafting.recipe.undefined.description"] = "Ceci est une recette non définie.",
    ["crafting.workbench.undefined.name"] = "Établi non défini",
    ["crafting.workbench.undefined.description"] = "Ceci est un établi non défini.",
})
