if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["settings.title"] = "Налаштування",
    ["settings.description"] = "Налаштуйте керування, звук та інтерфейс.",
    ["settings.hint.keybind"] = "Клацніть, потім натисніть клавішу, кнопку миші або прокрутіть колесо, щоб призначити. Правий клік відновлює типове значення.",
    ["settings.hint.listening"] = "Натисніть клавішу, кнопку миші або прокрутіть колесо, щоб призначити. Esc або клік деінде скасовують.",
    ["settings.hint.slider"] = "Перетягніть, щоб змінити. Клацніть число, щоб ввести точне значення.",
    ["settings.hint.search"] = "Шукає за назвами налаштувань, категоріями й описами; мають збігатися всі слова. Esc очищає пошук.",
    ["settings.count.one"] = "{1} налаштування",
    ["settings.count.other"] = "{1} налаштувань",
    ["settings.count.few"] = "{1} налаштування",
    ["settings.count.many"] = "{1} налаштувань",
    ["settings.search"] = "Пошук",
    ["settings.search.placeholder"] = "Пошук налаштувань",
    ["settings.search.clear"] = "Очистити",
    ["settings.search.clear.tip"] = "Очистити пошук",
    ["settings.search.results"] = "Результати",
    ["settings.search.showing"] = "Показано {1} з {2}.",
    ["settings.search.empty.title"] = "Немає відповідних налаштувань",
    ["settings.search.empty.body"] = "Нічого не знайдено. Спробуйте інше слово або очистіть пошук.",
    ["settings.empty.title"] = "Немає налаштувань",
    ["settings.empty.body"] = "Тут поки що нічого змінити. Налаштування з'являються, коли фреймворк або сервер їх додає.",
})
