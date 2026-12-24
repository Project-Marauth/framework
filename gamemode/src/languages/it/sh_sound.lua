if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["sound.category.audio"] = "Audio",
    ["sound.option.enabled"] = "Punti audio ambientali",
    ["sound.option.volume"] = "Volume audio ambientale",
    ["sound.option.occlusion"] = "Occlusione audio",
    ["sound.option.occlusionStrength"] = "Intensità dell'occlusione",
    ["sound.option.smoothing"] = "Velocità di dissolvenza del volume",
    ["sound.option.tickRate"] = "Frequenza di aggiornamento",
    ["sound.option.muteUnfocused"] = "Silenzia quando esci dalla finestra",
})
