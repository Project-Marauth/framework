if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["voice.category.keybinds"] = "Klawisze",
    ["voice.label.speak"] = "Mowa",
    ["voice.label.whisper"] = "Szept",
    ["voice.label.yell"] = "Krzyk",
    ["voice.mode.speak"] = "mowa",
    ["voice.mode.whisper"] = "szept",
    ["voice.mode.yell"] = "krzyk",
    ["voice.option.key"] = "Tryb głosu",
    ["voice.verb.speak"] = "Mówienie",
    ["voice.verb.whisper"] = "Szeptanie",
    ["voice.verb.yell"] = "Krzyczenie",
})
