if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["spawn.title"] = "Оберіть точку появи",
    ["spawn.zone.count.one"] = "{1} позиція",
    ["spawn.zone.count.other"] = "{1} позицій",
    ["spawn.zone.count.few"] = "{1} позиції",
    ["spawn.zone.count.many"] = "{1} позицій",
    ["spawn.noZones.faction"] = "Вашій фракції не призначено зон появи на {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] У вас немає дозволу на цю команду.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] Цільового гравця не знайдено.",
    ["spawn.command.noZones"] = "[marauth.spawn] У {1} немає зон появи на {2}.",
    ["spawn.refuse.expired"] = "Ваш вибір точки появи застарів.",
    ["spawn.refuse.noLongerCurrent"] = "Цей вибір точки появи більше не актуальний.",
    ["spawn.refuse.malformed"] = "Некоректний вибір точки появи.",
    ["spawn.refuse.notPlaying"] = "Ви не граєте персонажем.",
    ["spawn.refuse.notAvailable"] = "Ця точка появи вам недоступна.",
    ["spawn.refuse.unresolved"] = "Не вдалося визначити цю точку появи.",
    ["spawn.chosen"] = "Точку появи обрано за вас.",
})
