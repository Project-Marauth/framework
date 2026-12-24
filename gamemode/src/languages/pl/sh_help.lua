if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["help.tab.title"] = "Pomoc",
    ["help.tab.description"] = "Kontaktuj się z personelem przez zgłoszenia do pomocy i przeglądaj przewodniki serwera, linie głosowe oraz twórców.",
    ["help.empty.title"] = "Brak stron pomocy",
    ["help.empty.body"] = "Strony pojawią się tutaj, gdy framework lub schemat je zarejestruje.",
})
