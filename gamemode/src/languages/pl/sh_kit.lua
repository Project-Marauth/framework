if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["kit.back"] = "Wstecz",
    ["kit.cancel"] = "Anuluj",
    ["kit.close"] = "Zamknij",
    ["kit.menu"] = "Menu",
    ["kit.message"] = "Wiadomość",
    ["kit.search"] = "Szukaj",
    ["kit.key.none"] = "Brak",
    ["kit.key.listening"] = "Naciśnij klawisz",
    ["kit.empty.title"] = "Nic tu nie ma",
    ["kit.empty.body"] = "Na tej karcie nie ma nic dostępnego dla ciebie.",
    ["kit.split.empty.title"] = "Nic nie wybrano",
    ["kit.split.empty.body"] = "Wybierz pozycję z listy, aby zobaczyć ją tutaj.",
    ["kit.age.now"] = "przed chwilą",
    ["kit.age.minutes"] = "{1} min temu",
    ["kit.age.hours"] = "{1} godz. temu",
    ["kit.age.days"] = "{1} d temu",
})
