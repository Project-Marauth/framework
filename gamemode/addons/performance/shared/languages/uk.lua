if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["performance.category.interface"] = "Інтерфейс",
    ["performance.option.offer"] = "Пропонувати режим продуктивності",
    ["performance.option.offer.description"] = "Пропонувати легші налаштування, коли гра довго працює повільно.",
    ["performance.list.and"] = "{1} і {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Низька частота кадрів",
    ["performance.offer.body"] = "Частота кадрів у вашій грі приблизно {1} FPS. Режим продуктивності знижує те, що найбільше навантажує слабші комп'ютери: {2}. Будь-що з цього можна змінити пізніше в налаштуваннях меню F1.",
    ["performance.offer.keep"] = "Залишити мої налаштування",
    ["performance.offer.accept"] = "Увімкнути режим продуктивності",
    ["performance.notice.later"] = "Режим продуктивності можна увімкнути пізніше в налаштуваннях меню F1.",
    ["performance.notice.on"] = "Режим продуктивності увімкнено. Змінити його можна в налаштуваннях меню F1.",
})
