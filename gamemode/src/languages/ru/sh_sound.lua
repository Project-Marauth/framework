if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["sound.category.audio"] = "Звук",
    ["sound.option.enabled"] = "Точки фонового звука",
    ["sound.option.volume"] = "Громкость фонового звука",
    ["sound.option.occlusion"] = "Перекрытие звука",
    ["sound.option.occlusionStrength"] = "Сила перекрытия",
    ["sound.option.smoothing"] = "Скорость изменения громкости",
    ["sound.option.tickRate"] = "Частота обновления",
    ["sound.option.muteUnfocused"] = "Выключать звук при сворачивании",
})
