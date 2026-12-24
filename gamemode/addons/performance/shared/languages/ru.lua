if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["performance.category.interface"] = "Интерфейс",
    ["performance.option.offer"] = "Предлагать режим производительности",
    ["performance.option.offer.description"] = "Предлагать более лёгкие настройки, когда игра долго идёт медленно.",
    ["performance.list.and"] = "{1} и {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Низкий FPS",
    ["performance.offer.body"] = "Игра работает примерно на {1} кадрах в секунду. Режим производительности снижает то, что сильнее всего нагружает слабые компьютеры: {2}. Всё это можно изменить позже в настройках меню F1.",
    ["performance.offer.keep"] = "Оставить мои настройки",
    ["performance.offer.accept"] = "Включить режим производительности",
    ["performance.notice.later"] = "Режим производительности можно включить позже в настройках меню F1.",
    ["performance.notice.on"] = "Режим производительности включён. Изменить его можно в настройках меню F1.",
})
