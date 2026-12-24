if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["scoreboard.players"] = "Oyuncular: {1}/{2}",
    ["scoreboard.version"] = "Sürüm: {1}",
    ["scoreboard.unknown"] = "Bilinmiyor",
    ["scoreboard.nav.website"] = "Web sitesi",
    ["scoreboard.menu.copy_steam_name"] = "Steam adını kopyala",
    ["scoreboard.menu.copy_character_name"] = "Karakter adını kopyala",
    ["scoreboard.menu.copy_steamid"] = "SteamID'yi kopyala",
    ["scoreboard.menu.copy_steamid64"] = "SteamID64'ü kopyala",
    ["scoreboard.menu.open_profile"] = "Steam profilini aç",
    ["scoreboard.menu.cancel"] = "İptal",
    ["scoreboard.faction.none"] = "Fraksiyon yok",
    ["scoreboard.group.user"] = "Kullanıcı",
    ["scoreboard.bot"] = "Bot",
})
