if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["settings.title"] = "Einstellungen",
    ["settings.description"] = "Passe deine Steuerung, Audio- und Oberflächeneinstellungen an.",
    ["settings.hint.keybind"] = "Klicke, dann drücke eine Taste, eine Maustaste oder dreh am Rad, um sie zuzuweisen. Rechtsklick stellt den Standard wieder her.",
    ["settings.hint.listening"] = "Drücke eine Taste, eine Maustaste oder dreh am Rad, um sie zuzuweisen. Escape oder ein Klick woanders bricht ab.",
    ["settings.hint.slider"] = "Ziehen zum Anpassen. Klicke auf die Zahl, um einen genauen Wert einzugeben.",
    ["settings.hint.search"] = "Findet Einstellungsnamen, Kategorien und Beschreibungen; jedes Wort muss vorkommen. Escape leert die Suche.",
    ["settings.count.one"] = "{1} Einstellung",
    ["settings.count.other"] = "{1} Einstellungen",
    ["settings.search"] = "Suchen",
    ["settings.search.placeholder"] = "Einstellungen durchsuchen",
    ["settings.search.clear"] = "Leeren",
    ["settings.search.clear.tip"] = "Suche leeren",
    ["settings.search.results"] = "Ergebnisse",
    ["settings.search.showing"] = "{1} von {2} werden angezeigt.",
    ["settings.search.empty.title"] = "Keine passenden Einstellungen",
    ["settings.search.empty.body"] = "Nichts passt zu dieser Suche. Versuche ein anderes Wort oder leere die Suche.",
    ["settings.empty.title"] = "Keine Einstellungen",
    ["settings.empty.body"] = "Hier gibt es bisher nichts zu ändern. Einstellungen erscheinen, sobald das Framework oder der Server welche hinzufügt.",
})
