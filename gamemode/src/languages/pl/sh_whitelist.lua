if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["whitelist.blacklist.plain"] = "Ta {1} jest dla ciebie zablokowana.",
    ["whitelist.blacklist.reason"] = "Ta {1} jest dla ciebie zablokowana: {2}",
    ["whitelist.blacklist.scope"] = "nieprawidłowy zakres",
    ["whitelist.blacklist.steamid"] = "nieprawidłowy SteamID",
    ["whitelist.blacklist.target"] = "nieprawidłowy cel",
    ["whitelist.denied.class"] = "Nie jesteś na białej liście tej klasy.",
    ["whitelist.denied.faction"] = "Nie jesteś na białej liście tej frakcji.",
    ["whitelist.kind.class"] = "klasa",
    ["whitelist.kind.faction"] = "frakcja",
    ["whitelist.revoked"] = "Twoja pozycja na białej liście dla tej roli została cofnięta. Przywrócono cię do domyślnej roli.",
})
