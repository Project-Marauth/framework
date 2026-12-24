if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["autowalk.category.gameplay"] = "Геймплей",
    ["autowalk.option.enabled"] = "Автоходьба під час набору тексту",
    ["autowalk.option.keep"] = "Автоходьба триває після чату",
    ["autowalk.option.modifiers"] = "Автоходьба утримує біг / присідання",
    ["autowalk.option.anykey"] = "Автоходьба зупиняється від будь-якої клавіші",
})
