if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["scoreboard.players"] = "Players: {1}/{2}",
    ["scoreboard.version"] = "Version: {1}",
    ["scoreboard.unknown"] = "Unknown",
    ["scoreboard.nav.website"] = "Website",
    ["scoreboard.menu.copy_steam_name"] = "Copy Steam Name",
    ["scoreboard.menu.copy_character_name"] = "Copy Character Name",
    ["scoreboard.menu.copy_steamid"] = "Copy SteamID",
    ["scoreboard.menu.copy_steamid64"] = "Copy SteamID64",
    ["scoreboard.menu.open_profile"] = "Open Steam Profile",
    ["scoreboard.menu.cancel"] = "Cancel",
    ["scoreboard.faction.none"] = "No Faction",
    ["scoreboard.group.user"] = "User",
    ["scoreboard.bot"] = "Bot",
})
