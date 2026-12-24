if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["settings.title"] = "Настройки",
    ["settings.description"] = "Настройте управление, звук и параметры интерфейса.",
    ["settings.hint.keybind"] = "Нажмите, затем нажмите клавишу, кнопку мыши или прокрутите колёсико, чтобы назначить. ПКМ возвращает значение по умолчанию.",
    ["settings.hint.listening"] = "Нажмите клавишу, кнопку мыши или прокрутите колёсико, чтобы назначить. Esc или клик в другом месте отменяет.",
    ["settings.hint.slider"] = "Перетащите, чтобы изменить. Нажмите на число, чтобы ввести точное значение.",
    ["settings.hint.search"] = "Ищет по названиям настроек, категориям и описаниям; каждое слово должно присутствовать. Esc очищает поиск.",
    ["settings.count.one"] = "{1} настройка",
    ["settings.count.other"] = "{1} настройки",
    ["settings.count.few"] = "{1} настройки",
    ["settings.count.many"] = "{1} настроек",
    ["settings.search"] = "Поиск",
    ["settings.search.placeholder"] = "Поиск настроек",
    ["settings.search.clear"] = "Очистить",
    ["settings.search.clear.tip"] = "Очистить поиск",
    ["settings.search.results"] = "Результаты",
    ["settings.search.showing"] = "Показано: {1} из {2}.",
    ["settings.search.empty.title"] = "Подходящих настроек нет",
    ["settings.search.empty.body"] = "По этому запросу ничего не найдено. Попробуйте другое слово или очистите поиск.",
    ["settings.empty.title"] = "Настроек нет",
    ["settings.empty.body"] = "Здесь пока нечего менять. Настройки появятся, когда их добавит фреймворк или сервер.",
})
