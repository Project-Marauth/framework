if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["ammohud.category.interface"] = "Интерфейс",
    ["ammohud.option.enabled"] = "Счётчик патронов",
    ["ammohud.option.scale"] = "Масштаб счётчика патронов",
    ["ammohud.clip"] = "МАГ. {1}",
    ["ammohud.reserve"] = "ЗАП. {1}",
})
