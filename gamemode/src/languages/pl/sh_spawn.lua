if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["spawn.title"] = "Wybierz punkt odrodzenia",
    ["spawn.zone.count.one"] = "{1} pozycja",
    ["spawn.zone.count.other"] = "{1} pozycji",
    ["spawn.zone.count.few"] = "{1} pozycje",
    ["spawn.zone.count.many"] = "{1} pozycji",
    ["spawn.noZones.faction"] = "Twoja frakcja nie ma stref odrodzenia na {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Nie masz uprawnień do uruchomienia tego polecenia.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] nie znaleziono docelowego gracza.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} nie ma stref odrodzenia na {2}.",
    ["spawn.refuse.expired"] = "Twój wybór punktu odrodzenia wygasł.",
    ["spawn.refuse.noLongerCurrent"] = "Ten wybór punktu odrodzenia jest już nieaktualny.",
    ["spawn.refuse.malformed"] = "Uszkodzony wybór punktu odrodzenia.",
    ["spawn.refuse.notPlaying"] = "Nie grasz żadną postacią.",
    ["spawn.refuse.notAvailable"] = "Ten punkt odrodzenia nie jest dla ciebie dostępny.",
    ["spawn.refuse.unresolved"] = "Nie udało się ustalić tego punktu odrodzenia.",
    ["spawn.chosen"] = "Wybrano dla ciebie punkt odrodzenia.",
})
