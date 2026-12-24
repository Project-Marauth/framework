if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["autowalk.category.gameplay"] = "Геймплей",
    ["autowalk.option.enabled"] = "Автоходьба при наборе текста",
    ["autowalk.option.keep"] = "Автоходьба продолжается после чата",
    ["autowalk.option.modifiers"] = "Автоходьба удерживает спринт / присед",
    ["autowalk.option.anykey"] = "Автоходьба останавливается по любой клавише",
})
