if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["frisk.action.search.label"] = "Обшукати",
    ["frisk.action.search.description"] = "Переглянути речі, які несе ця людина",
    ["frisk.error.search"] = "Щось пішло не так під час обшуку.",
    ["frisk.interaction.searching"] = "Обшук...",
    ["frisk.notice.searched"] = "Хтось обшукує вас.",
    ["frisk.refuse.default"] = "Ви не можете обшукати цього гравця.",
    ["frisk.refuse.deposit"] = "Ви не можете нічого покласти на цього гравця.",
    ["frisk.refuse.far"] = "Ви занадто далеко.",
    ["frisk.refuse.issued"] = "Видане спорядження не можна забрати.",
    ["frisk.refuse.notrestrained"] = "Цей гравець не скутий.",
    ["frisk.refuse.now"] = "Зараз ви не можете цього зробити.",
    ["frisk.refuse.restrained"] = "Не можна цього робити, коли ви скуті.",
    ["frisk.refuse.take"] = "Це не можна забрати у цього гравця.",
    ["frisk.storage.name"] = "Особисті речі",
    ["frisk.storage.title"] = "ОСОБИСТІ РЕЧІ",
    ["frisk.subject.label"] = "Обшук",
    ["frisk.subject.note"] = "Ці предмети досі в цієї людини, а не у вас. Перетягніть один у свій інвентар, щоб забрати.",
    ["frisk.subject.unknown"] = "Невідомо",
    ["frisk.uncuff.default"] = "Ви не можете зняти з них наручники.",
    ["frisk.uncuff.notcuffed"] = "Цей гравець не в наручниках.",
})
