if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["sound.category.audio"] = "音频",
    ["sound.option.enabled"] = "环境音效点",
    ["sound.option.volume"] = "环境音效音量",
    ["sound.option.occlusion"] = "声音遮挡",
    ["sound.option.occlusionStrength"] = "遮挡强度",
    ["sound.option.smoothing"] = "音量淡变速度",
    ["sound.option.tickRate"] = "更新频率",
    ["sound.option.muteUnfocused"] = "切到后台时静音",
})
