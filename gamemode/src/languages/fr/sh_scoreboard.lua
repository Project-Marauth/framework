if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["scoreboard.players"] = "Joueurs : {1}/{2}",
    ["scoreboard.version"] = "Version : {1}",
    ["scoreboard.unknown"] = "Inconnu",
    ["scoreboard.nav.website"] = "Site web",
    ["scoreboard.menu.copy_steam_name"] = "Copier le nom Steam",
    ["scoreboard.menu.copy_character_name"] = "Copier le nom du personnage",
    ["scoreboard.menu.copy_steamid"] = "Copier le SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Copier le SteamID64",
    ["scoreboard.menu.open_profile"] = "Ouvrir le profil Steam",
    ["scoreboard.menu.cancel"] = "Annuler",
    ["scoreboard.faction.none"] = "Aucune faction",
    ["scoreboard.group.user"] = "Utilisateur",
    ["scoreboard.bot"] = "Bot",
})
