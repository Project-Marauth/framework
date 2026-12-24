if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["help.tab.title"] = "Hilfe",
    ["help.tab.description"] = "Erreiche das Team über Support-Tickets und durchsuche Server-Anleitungen, Sprachzeilen und Mitwirkende.",
    ["help.empty.title"] = "Keine Hilfeseiten",
    ["help.empty.body"] = "Seiten erscheinen hier, sobald das Framework oder das Schema sie registriert.",
})
