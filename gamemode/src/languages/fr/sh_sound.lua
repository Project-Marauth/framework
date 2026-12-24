if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["sound.category.audio"] = "Audio",
    ["sound.option.enabled"] = "Points de son d'ambiance",
    ["sound.option.volume"] = "Volume d'ambiance",
    ["sound.option.occlusion"] = "Occlusion sonore",
    ["sound.option.occlusionStrength"] = "Intensité de l'occlusion",
    ["sound.option.smoothing"] = "Vitesse de fondu du volume",
    ["sound.option.tickRate"] = "Fréquence de mise à jour",
    ["sound.option.muteUnfocused"] = "Couper le son hors fenêtre",
})
