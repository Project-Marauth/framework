if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["scoreboard.players"] = "Spieler: {1}/{2}",
    ["scoreboard.version"] = "Version: {1}",
    ["scoreboard.unknown"] = "Unbekannt",
    ["scoreboard.nav.website"] = "Website",
    ["scoreboard.menu.copy_steam_name"] = "Steam-Namen kopieren",
    ["scoreboard.menu.copy_character_name"] = "Charakternamen kopieren",
    ["scoreboard.menu.copy_steamid"] = "SteamID kopieren",
    ["scoreboard.menu.copy_steamid64"] = "SteamID64 kopieren",
    ["scoreboard.menu.open_profile"] = "Steam-Profil öffnen",
    ["scoreboard.menu.cancel"] = "Abbrechen",
    ["scoreboard.faction.none"] = "Keine Fraktion",
    ["scoreboard.group.user"] = "Benutzer",
    ["scoreboard.bot"] = "Bot",
})
