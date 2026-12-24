if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["scoreboard.players"] = "Giocatori: {1}/{2}",
    ["scoreboard.version"] = "Versione: {1}",
    ["scoreboard.unknown"] = "Sconosciuto",
    ["scoreboard.nav.website"] = "Sito",
    ["scoreboard.menu.copy_steam_name"] = "Copia nome Steam",
    ["scoreboard.menu.copy_character_name"] = "Copia nome del personaggio",
    ["scoreboard.menu.copy_steamid"] = "Copia SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Copia SteamID64",
    ["scoreboard.menu.open_profile"] = "Apri profilo Steam",
    ["scoreboard.menu.cancel"] = "Annulla",
    ["scoreboard.faction.none"] = "Nessuna fazione",
    ["scoreboard.group.user"] = "Utente",
    ["scoreboard.bot"] = "Bot",
})
