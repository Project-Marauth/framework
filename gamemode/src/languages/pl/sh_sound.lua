if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["sound.category.audio"] = "Dźwięk",
    ["sound.option.enabled"] = "Punkty dźwięków otoczenia",
    ["sound.option.volume"] = "Głośność dźwięków otoczenia",
    ["sound.option.occlusion"] = "Zasłanianie dźwięku",
    ["sound.option.occlusionStrength"] = "Siła zasłaniania",
    ["sound.option.smoothing"] = "Prędkość zanikania głośności",
    ["sound.option.tickRate"] = "Częstotliwość aktualizacji",
    ["sound.option.muteUnfocused"] = "Wycisz, gdy okno jest nieaktywne",
})
