if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["scoreboard.players"] = "Гравців: {1}/{2}",
    ["scoreboard.version"] = "Версія: {1}",
    ["scoreboard.unknown"] = "Невідомо",
    ["scoreboard.nav.website"] = "Сайт",
    ["scoreboard.menu.copy_steam_name"] = "Копіювати ім'я Steam",
    ["scoreboard.menu.copy_character_name"] = "Копіювати ім'я персонажа",
    ["scoreboard.menu.copy_steamid"] = "Копіювати SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Копіювати SteamID64",
    ["scoreboard.menu.open_profile"] = "Відкрити профіль Steam",
    ["scoreboard.menu.cancel"] = "Скасувати",
    ["scoreboard.faction.none"] = "Без фракції",
    ["scoreboard.group.user"] = "Користувач",
    ["scoreboard.bot"] = "Бот",
})
