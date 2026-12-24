if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["voice.category.keybinds"] = "Touches",
    ["voice.label.speak"] = "Parler",
    ["voice.label.whisper"] = "Chuchoter",
    ["voice.label.yell"] = "Crier",
    ["voice.mode.speak"] = "parler",
    ["voice.mode.whisper"] = "chuchoter",
    ["voice.mode.yell"] = "crier",
    ["voice.option.key"] = "Mode vocal",
    ["voice.verb.speak"] = "En train de parler",
    ["voice.verb.whisper"] = "En train de chuchoter",
    ["voice.verb.yell"] = "En train de crier",
})
