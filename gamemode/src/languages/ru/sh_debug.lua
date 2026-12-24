if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["debug.category"] = "Отладка",
    ["debug.option.toolDescription"] = "Показывать этот раздел отладки, когда активен его инструмент или функция.",
    ["debug.option.developerDescription"] = "Показывать этот раздел отладки, пока включён режим разработчика (developer 1).",
})
