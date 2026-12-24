if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["sound.category.audio"] = "Audio",
    ["sound.option.enabled"] = "Umgebungsklangpunkte",
    ["sound.option.volume"] = "Lautstärke der Umgebungsklänge",
    ["sound.option.occlusion"] = "Schallverdeckung",
    ["sound.option.occlusionStrength"] = "Stärke der Verdeckung",
    ["sound.option.smoothing"] = "Geschwindigkeit des Lautstärkeübergangs",
    ["sound.option.tickRate"] = "Aktualisierungsrate",
    ["sound.option.muteUnfocused"] = "Stummschalten, wenn das Fenster nicht aktiv ist",
})
