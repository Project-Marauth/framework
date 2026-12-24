if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["voice.category.keybinds"] = "按键绑定",
    ["voice.label.speak"] = "说话",
    ["voice.label.whisper"] = "低语",
    ["voice.label.yell"] = "大喊",
    ["voice.mode.speak"] = "说话",
    ["voice.mode.whisper"] = "低语",
    ["voice.mode.yell"] = "大喊",
    ["voice.option.key"] = "语音模式",
    ["voice.verb.speak"] = "正在说话",
    ["voice.verb.whisper"] = "正在低语",
    ["voice.verb.yell"] = "正在大喊",
})
