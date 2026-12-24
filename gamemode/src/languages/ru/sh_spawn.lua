if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["spawn.title"] = "Выбор точки появления",
    ["spawn.zone.count.one"] = "{1} позиция",
    ["spawn.zone.count.other"] = "{1} позиции",
    ["spawn.zone.count.few"] = "{1} позиции",
    ["spawn.zone.count.many"] = "{1} позиций",
    ["spawn.noZones.faction"] = "У вашей фракции нет зон появления на {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] У вас нет права на выполнение этой команды.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] целевой игрок не найден.",
    ["spawn.command.noZones"] = "[marauth.spawn] У {1} нет зон появления на {2}.",
    ["spawn.refuse.expired"] = "Ваш выбор точки появления истёк.",
    ["spawn.refuse.noLongerCurrent"] = "Этот выбор точки появления больше не актуален.",
    ["spawn.refuse.malformed"] = "Некорректный выбор точки появления.",
    ["spawn.refuse.notPlaying"] = "Вы не играете за персонажа.",
    ["spawn.refuse.notAvailable"] = "Эта точка появления вам недоступна.",
    ["spawn.refuse.unresolved"] = "Не удалось определить эту точку появления.",
    ["spawn.chosen"] = "Точка появления выбрана за вас.",
})
