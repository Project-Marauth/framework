if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["debug.category"] = "Débogage",
    ["debug.option.toolDescription"] = "Affiche cette section de débogage lorsque son outil ou sa fonction est actif.",
    ["debug.option.developerDescription"] = "Affiche cette section de débogage lorsque le mode développeur est activé (developer 1).",
})
