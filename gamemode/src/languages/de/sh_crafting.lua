if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["crafting.recipe.undefined.name"] = "Undefiniertes Rezept",
    ["crafting.recipe.undefined.description"] = "Dies ist ein undefiniertes Rezept.",
    ["crafting.workbench.undefined.name"] = "Undefinierte Werkbank",
    ["crafting.workbench.undefined.description"] = "Dies ist eine undefinierte Werkbank.",
})
