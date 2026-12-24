if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["editortext.command.description"] = "Показати або приховати нотатки, залишені на карті її творцями.",
    ["editortext.command.name"] = "Мітки карти",
    ["editortext.hidden"] = "Мітки карти приховано.",
    ["editortext.none"] = "На цій карті немає міток.",
    ["editortext.option.distance"] = "Дальність міток карти",
    ["editortext.privilege.description"] = "Бачити нотатки, залишені на карті її творцями.",
    ["editortext.privilege.name"] = "Перегляд міток карти",
    ["editortext.shown"] = "Мітки карти показано.",
})
