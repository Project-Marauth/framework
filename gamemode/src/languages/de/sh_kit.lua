if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["kit.back"] = "Zurück",
    ["kit.cancel"] = "Abbrechen",
    ["kit.close"] = "Schließen",
    ["kit.menu"] = "Menü",
    ["kit.message"] = "Nachricht",
    ["kit.search"] = "Suchen",
    ["kit.key.none"] = "Keine",
    ["kit.key.listening"] = "Taste drücken",
    ["kit.empty.title"] = "Hier ist nichts",
    ["kit.empty.body"] = "In diesem Tab gibt es nichts, was dir zur Verfügung steht.",
    ["kit.split.empty.title"] = "Nichts ausgewählt",
    ["kit.split.empty.body"] = "Wähle einen Eintrag aus der Liste, um ihn hier zu sehen.",
    ["kit.age.now"] = "gerade eben",
    ["kit.age.minutes"] = "vor {1} Min.",
    ["kit.age.hours"] = "vor {1} Std.",
    ["kit.age.days"] = "vor {1} T.",
})
