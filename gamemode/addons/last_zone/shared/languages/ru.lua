if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["lastzone.category.spawning"] = "Спавн",
    ["lastzone.field.return"] = "Возвращаться сюда при повторном входе",
    ["lastzone.option.label"] = "Последнее местоположение",
})
