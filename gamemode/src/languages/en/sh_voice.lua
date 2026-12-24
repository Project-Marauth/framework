if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["voice.category.keybinds"] = "Keybinds",
    ["voice.label.speak"] = "Speak",
    ["voice.label.whisper"] = "Whisper",
    ["voice.label.yell"] = "Yell",
    ["voice.mode.speak"] = "speak",
    ["voice.mode.whisper"] = "whisper",
    ["voice.mode.yell"] = "yell",
    ["voice.option.key"] = "Voice Mode",
    ["voice.verb.speak"] = "Speaking",
    ["voice.verb.whisper"] = "Whispering",
    ["voice.verb.yell"] = "Yelling",
})
