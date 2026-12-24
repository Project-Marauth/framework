if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["voice.category.keybinds"] = "Tastenbelegung",
    ["voice.label.speak"] = "Sprechen",
    ["voice.label.whisper"] = "Flüstern",
    ["voice.label.yell"] = "Schreien",
    ["voice.mode.speak"] = "sprechen",
    ["voice.mode.whisper"] = "flüstern",
    ["voice.mode.yell"] = "schreien",
    ["voice.option.key"] = "Sprachmodus",
    ["voice.verb.speak"] = "Sprechend",
    ["voice.verb.whisper"] = "Flüsternd",
    ["voice.verb.yell"] = "Schreiend",
})
