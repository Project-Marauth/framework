if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["autowalk.category.gameplay"] = "Gameplay",
    ["autowalk.option.enabled"] = "Automatisch gehen beim Tippen",
    ["autowalk.option.keep"] = "Automatisch gehen läuft nach dem Chat weiter",
    ["autowalk.option.modifiers"] = "Automatisch gehen hält Sprint / Ducken",
    ["autowalk.option.anykey"] = "Automatisch gehen stoppt bei jeder Taste",
})
