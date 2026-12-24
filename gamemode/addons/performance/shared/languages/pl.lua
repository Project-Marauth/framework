if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["performance.category.interface"] = "Interfejs",
    ["performance.option.offer"] = "Oferuj tryb wydajności",
    ["performance.option.offer.description"] = "Proponuj lżejsze ustawienia, gdy gra stale działa wolno.",
    ["performance.list.and"] = "{1} i {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Niska liczba klatek",
    ["performance.offer.body"] = "Gra działa od dłuższego czasu z mniej więcej {1} klatkami na sekundę. Tryb wydajności obniża to, co najbardziej obciąża słabsze komputery: {2}. Wszystko to możesz później zmienić w Ustawieniach w menu F1.",
    ["performance.offer.keep"] = "Zachowaj moje ustawienia",
    ["performance.offer.accept"] = "Użyj trybu wydajności",
    ["performance.notice.later"] = "Tryb wydajności można włączyć później w Ustawieniach w menu F1.",
    ["performance.notice.on"] = "Tryb wydajności jest włączony. Wszystko zmienisz w Ustawieniach w menu F1.",
})
