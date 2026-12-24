if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["sound.category.audio"] = "Audio",
    ["sound.option.enabled"] = "Puntos de sonido ambiental",
    ["sound.option.volume"] = "Volumen del sonido ambiental",
    ["sound.option.occlusion"] = "Oclusión de sonido",
    ["sound.option.occlusionStrength"] = "Intensidad de la oclusión",
    ["sound.option.smoothing"] = "Velocidad de fundido de volumen",
    ["sound.option.tickRate"] = "Frecuencia de actualización",
    ["sound.option.muteUnfocused"] = "Silenciar al cambiar de ventana",
})
