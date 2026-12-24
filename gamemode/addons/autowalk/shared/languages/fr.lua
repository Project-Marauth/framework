if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["autowalk.category.gameplay"] = "Gameplay",
    ["autowalk.option.enabled"] = "Marche automatique pendant la saisie",
    ["autowalk.option.keep"] = "La marche automatique continue après le chat",
    ["autowalk.option.modifiers"] = "La marche automatique maintient sprint / accroupi",
    ["autowalk.option.anykey"] = "La marche automatique s'arrête à n'importe quelle touche",
})
