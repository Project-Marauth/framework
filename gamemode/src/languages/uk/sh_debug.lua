if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["debug.category"] = "Налагодження",
    ["debug.option.toolDescription"] = "Показувати цей розділ налагодження, коли його інструмент або функція активні.",
    ["debug.option.developerDescription"] = "Показувати цей розділ налагодження, коли ввімкнено режим розробника (developer 1).",
})
