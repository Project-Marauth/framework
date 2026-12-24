if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["scoreboard.players"] = "Jugadores: {1}/{2}",
    ["scoreboard.version"] = "Versión: {1}",
    ["scoreboard.unknown"] = "Desconocido",
    ["scoreboard.nav.website"] = "Web",
    ["scoreboard.menu.copy_steam_name"] = "Copiar nombre de Steam",
    ["scoreboard.menu.copy_character_name"] = "Copiar nombre del personaje",
    ["scoreboard.menu.copy_steamid"] = "Copiar SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Copiar SteamID64",
    ["scoreboard.menu.open_profile"] = "Abrir perfil de Steam",
    ["scoreboard.menu.cancel"] = "Cancelar",
    ["scoreboard.faction.none"] = "Sin facción",
    ["scoreboard.group.user"] = "Usuario",
    ["scoreboard.bot"] = "Bot",
})
