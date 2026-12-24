if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["scoreboard.players"] = "Игроки: {1}/{2}",
    ["scoreboard.version"] = "Версия: {1}",
    ["scoreboard.unknown"] = "Неизвестно",
    ["scoreboard.nav.website"] = "Сайт",
    ["scoreboard.menu.copy_steam_name"] = "Копировать имя Steam",
    ["scoreboard.menu.copy_character_name"] = "Копировать имя персонажа",
    ["scoreboard.menu.copy_steamid"] = "Копировать SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Копировать SteamID64",
    ["scoreboard.menu.open_profile"] = "Открыть профиль Steam",
    ["scoreboard.menu.cancel"] = "Отмена",
    ["scoreboard.faction.none"] = "Без фракции",
    ["scoreboard.group.user"] = "Пользователь",
    ["scoreboard.bot"] = "Бот",
})
