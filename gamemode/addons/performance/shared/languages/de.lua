if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["performance.category.interface"] = "Interface",
    ["performance.option.offer"] = "Leistungsmodus anbieten",
    ["performance.option.offer.description"] = "Schlägt leichtere Einstellungen vor, wenn das Spiel dauerhaft langsam läuft.",
    ["performance.list.and"] = "{1} und {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Niedrige Bildrate",
    ["performance.offer.body"] = "Dein Spiel läuft mit etwa {1} Bildern pro Sekunde. Der Leistungsmodus reduziert, was langsame Computer am meisten belastet: {2}. Du kannst alles davon später unter Einstellungen im F1-Menü ändern.",
    ["performance.offer.keep"] = "Meine Einstellungen behalten",
    ["performance.offer.accept"] = "Leistungsmodus verwenden",
    ["performance.notice.later"] = "Der Leistungsmodus kann später unter Einstellungen im F1-Menü eingeschaltet werden.",
    ["performance.notice.on"] = "Der Leistungsmodus ist eingeschaltet. Du kannst alles davon unter Einstellungen im F1-Menü ändern.",
})
