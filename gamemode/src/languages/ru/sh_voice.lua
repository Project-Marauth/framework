if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["voice.category.keybinds"] = "Клавиши",
    ["voice.label.speak"] = "Говорить",
    ["voice.label.whisper"] = "Шёпот",
    ["voice.label.yell"] = "Крик",
    ["voice.mode.speak"] = "говорить",
    ["voice.mode.whisper"] = "шёпот",
    ["voice.mode.yell"] = "крик",
    ["voice.option.key"] = "Режим голоса",
    ["voice.verb.speak"] = "Говорит",
    ["voice.verb.whisper"] = "Шепчет",
    ["voice.verb.yell"] = "Кричит",
})
