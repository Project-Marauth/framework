if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["sound.category.audio"] = "Audio",
    ["sound.option.enabled"] = "Ambient Sound Spots",
    ["sound.option.volume"] = "Ambient Sound Volume",
    ["sound.option.occlusion"] = "Sound Occlusion",
    ["sound.option.occlusionStrength"] = "Occlusion Strength",
    ["sound.option.smoothing"] = "Volume Fade Speed",
    ["sound.option.tickRate"] = "Update Rate",
    ["sound.option.muteUnfocused"] = "Mute When Tabbed Out",
})
