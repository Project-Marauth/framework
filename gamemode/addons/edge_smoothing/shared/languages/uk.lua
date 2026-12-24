if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["edges.category.interface"] = "Інтерфейс",
    ["edges.option.enabled"] = "Згладжування гострих кутів",
    ["edges.option.enabled.description"] = "Затінює гострі кути будівель так, ніби вони трохи заокруглені. Потребує GShader і сильно навантажує слабкі комп'ютери.",
    ["edges.option.radius"] = "Заокруглення кутів",
    ["edges.option.radius.description"] = "Ширина заокругленої частини кута в одиницях.",
    ["edges.option.strength"] = "Сила згладжування кутів",
    ["edges.option.highlight"] = "Відблиск на кутах",
    ["edges.option.highlight.description"] = "Скільки світла ловить заокруглений кут.",
    ["edges.performance"] = "згладжування гострих кутів",
})
