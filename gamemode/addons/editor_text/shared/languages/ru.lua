if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["editortext.command.description"] = "Показать или скрыть заметки, оставленные на карте её создателями.",
    ["editortext.command.name"] = "Метки карты",
    ["editortext.hidden"] = "Метки карты скрыты.",
    ["editortext.none"] = "На этой карте нет меток.",
    ["editortext.option.distance"] = "Дальность меток карты",
    ["editortext.privilege.description"] = "Видеть заметки, оставленные на карте её создателями.",
    ["editortext.privilege.name"] = "Просмотр меток карты",
    ["editortext.shown"] = "Метки карты показаны.",
})
