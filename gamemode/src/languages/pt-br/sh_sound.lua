if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["sound.category.audio"] = "Áudio",
    ["sound.option.enabled"] = "Pontos de som ambiente",
    ["sound.option.volume"] = "Volume do som ambiente",
    ["sound.option.occlusion"] = "Oclusão sonora",
    ["sound.option.occlusionStrength"] = "Força da oclusão",
    ["sound.option.smoothing"] = "Velocidade de transição do volume",
    ["sound.option.tickRate"] = "Taxa de atualização",
    ["sound.option.muteUnfocused"] = "Silenciar ao sair da janela",
})
