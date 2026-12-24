if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["edges.category.interface"] = "Интерфейс",
    ["edges.option.enabled"] = "Сглаживание острых углов",
    ["edges.option.enabled.description"] = "Затеняет острые углы зданий так, будто они слегка скруглены. Требует GShader и сильно нагружает слабые компьютеры.",
    ["edges.option.radius"] = "Скругление углов",
    ["edges.option.radius.description"] = "Ширина скруглённой части угла в единицах.",
    ["edges.option.strength"] = "Сила сглаживания углов",
    ["edges.option.highlight"] = "Блик на углах",
    ["edges.option.highlight.description"] = "Сколько света ловит скруглённый угол.",
    ["edges.performance"] = "сглаживание острых углов",
})
