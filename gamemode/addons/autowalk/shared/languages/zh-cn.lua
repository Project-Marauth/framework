if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["autowalk.category.gameplay"] = "玩法",
    ["autowalk.option.enabled"] = "输入时自动行走",
    ["autowalk.option.keep"] = "聊天后继续自动行走",
    ["autowalk.option.modifiers"] = "自动行走时保持冲刺 / 蹲伏",
    ["autowalk.option.anykey"] = "任意按键时停止自动行走",
})
