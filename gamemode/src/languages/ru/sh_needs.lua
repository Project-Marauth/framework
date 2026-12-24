if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["needs.hunger"] = "Голод",
    ["needs.hunger.fine"] = "Сыт",
    ["needs.hunger.low"] = "Голоден",
    ["needs.hunger.critical"] = "Истощён",
    ["needs.hunger.empty"] = "Умирает с голоду",
    ["needs.thirst"] = "Жажда",
    ["needs.thirst.fine"] = "Утолена",
    ["needs.thirst.low"] = "Сухость во рту",
    ["needs.thirst.critical"] = "Иссушен",
    ["needs.thirst.empty"] = "Обезвожен",
    ["needs.rest"] = "Отдых",
    ["needs.rest.fine"] = "Отдохнул",
    ["needs.rest.low"] = "Устал",
    ["needs.rest.critical"] = "Измотан",
    ["needs.rest.empty"] = "Без сна",
})
