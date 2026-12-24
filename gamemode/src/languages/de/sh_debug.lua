if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["debug.category"] = "Debug",
    ["debug.option.toolDescription"] = "Diesen Debug-Abschnitt zeigen, wenn sein Werkzeug oder seine Funktion aktiv ist.",
    ["debug.option.developerDescription"] = "Diesen Debug-Abschnitt zeigen, solange der Entwicklermodus aktiviert ist (developer 1).",
})
