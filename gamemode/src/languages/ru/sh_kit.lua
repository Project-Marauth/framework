if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["kit.back"] = "Назад",
    ["kit.cancel"] = "Отмена",
    ["kit.close"] = "Закрыть",
    ["kit.menu"] = "Меню",
    ["kit.message"] = "Сообщение",
    ["kit.search"] = "Поиск",
    ["kit.key.none"] = "Нет",
    ["kit.key.listening"] = "Нажмите клавишу",
    ["kit.empty.title"] = "Здесь ничего нет",
    ["kit.empty.body"] = "На этой вкладке для вас ничего нет.",
    ["kit.split.empty.title"] = "Ничего не выбрано",
    ["kit.split.empty.body"] = "Выберите запись из списка, чтобы увидеть её здесь.",
    ["kit.age.now"] = "только что",
    ["kit.age.minutes"] = "{1} мин назад",
    ["kit.age.hours"] = "{1} ч назад",
    ["kit.age.days"] = "{1} д назад",
})
