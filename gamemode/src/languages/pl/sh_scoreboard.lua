if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["scoreboard.players"] = "Gracze: {1}/{2}",
    ["scoreboard.version"] = "Wersja: {1}",
    ["scoreboard.unknown"] = "Nieznane",
    ["scoreboard.nav.website"] = "Strona",
    ["scoreboard.menu.copy_steam_name"] = "Kopiuj nazwę Steam",
    ["scoreboard.menu.copy_character_name"] = "Kopiuj imię postaci",
    ["scoreboard.menu.copy_steamid"] = "Kopiuj SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Kopiuj SteamID64",
    ["scoreboard.menu.open_profile"] = "Otwórz profil Steam",
    ["scoreboard.menu.cancel"] = "Anuluj",
    ["scoreboard.faction.none"] = "Brak frakcji",
    ["scoreboard.group.user"] = "Użytkownik",
    ["scoreboard.bot"] = "Bot",
})
