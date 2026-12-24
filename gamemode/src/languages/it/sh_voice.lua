if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["voice.category.keybinds"] = "Scorciatoie",
    ["voice.label.speak"] = "Parla",
    ["voice.label.whisper"] = "Sussurra",
    ["voice.label.yell"] = "Urla",
    ["voice.mode.speak"] = "parlato",
    ["voice.mode.whisper"] = "sussurro",
    ["voice.mode.yell"] = "urlo",
    ["voice.option.key"] = "Modalità voce",
    ["voice.verb.speak"] = "Parlando",
    ["voice.verb.whisper"] = "Sussurrando",
    ["voice.verb.yell"] = "Urlando",
})
