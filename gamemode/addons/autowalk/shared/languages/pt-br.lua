if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["autowalk.category.gameplay"] = "Jogabilidade",
    ["autowalk.option.enabled"] = "Andar automaticamente ao digitar",
    ["autowalk.option.keep"] = "Andar automaticamente continua após o chat",
    ["autowalk.option.modifiers"] = "Andar automaticamente mantém correr / agachar",
    ["autowalk.option.anykey"] = "Andar automaticamente para em qualquer tecla",
})
