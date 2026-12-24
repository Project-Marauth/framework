if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["crafting.recipe.undefined.name"] = "Неизвестный рецепт",
    ["crafting.recipe.undefined.description"] = "Это неизвестный рецепт.",
    ["crafting.workbench.undefined.name"] = "Неизвестный верстак",
    ["crafting.workbench.undefined.description"] = "Это неизвестный верстак.",
})
