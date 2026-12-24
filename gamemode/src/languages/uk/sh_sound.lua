if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["sound.category.audio"] = "Звук",
    ["sound.option.enabled"] = "Точки звукового оточення",
    ["sound.option.volume"] = "Гучність звукового оточення",
    ["sound.option.occlusion"] = "Оклюзія звуку",
    ["sound.option.occlusionStrength"] = "Сила оклюзії",
    ["sound.option.smoothing"] = "Швидкість згасання гучності",
    ["sound.option.tickRate"] = "Частота оновлення",
    ["sound.option.muteUnfocused"] = "Вимикати, коли вікно неактивне",
})
