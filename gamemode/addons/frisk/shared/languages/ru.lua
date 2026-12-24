if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["frisk.action.search.label"] = "Обыскать",
    ["frisk.action.search.description"] = "Просмотреть то, что при человеке",
    ["frisk.error.search"] = "Во время обыска что-то пошло не так.",
    ["frisk.interaction.searching"] = "Обыск...",
    ["frisk.notice.searched"] = "Кто-то обыскивает вас.",
    ["frisk.refuse.default"] = "Вы не можете обыскать этого человека.",
    ["frisk.refuse.deposit"] = "Вы не можете ничего положить на этого человека.",
    ["frisk.refuse.far"] = "Вы слишком далеко.",
    ["frisk.refuse.issued"] = "Выданное снаряжение нельзя забрать.",
    ["frisk.refuse.notrestrained"] = "Связывания нет.",
    ["frisk.refuse.now"] = "Сейчас нельзя этого сделать.",
    ["frisk.refuse.restrained"] = "Вы не можете этого сделать, пока связаны.",
    ["frisk.refuse.take"] = "Это нельзя забрать у этого человека.",
    ["frisk.storage.name"] = "Вещи",
    ["frisk.storage.title"] = "ВЕЩИ",
    ["frisk.subject.label"] = "Обыск",
    ["frisk.subject.note"] = "Эти предметы всё ещё на этом человеке, а не на вас. Перетащите любой в инвентарь, чтобы забрать.",
    ["frisk.subject.unknown"] = "Неизвестно",
    ["frisk.uncuff.default"] = "Снять наручники нельзя.",
    ["frisk.uncuff.notcuffed"] = "Наручников нет.",
})
