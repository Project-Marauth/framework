if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["voice.category.keybinds"] = "Клавіші",
    ["voice.label.speak"] = "Говорити",
    ["voice.label.whisper"] = "Шепотіти",
    ["voice.label.yell"] = "Кричати",
    ["voice.mode.speak"] = "розмова",
    ["voice.mode.whisper"] = "шепіт",
    ["voice.mode.yell"] = "крик",
    ["voice.option.key"] = "Режим голосу",
    ["voice.verb.speak"] = "Говорить",
    ["voice.verb.whisper"] = "Шепоче",
    ["voice.verb.yell"] = "Кричить",
})
