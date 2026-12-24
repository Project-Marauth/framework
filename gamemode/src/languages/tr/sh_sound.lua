if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["sound.category.audio"] = "Ses",
    ["sound.option.enabled"] = "Ortam ses noktaları",
    ["sound.option.volume"] = "Ortam ses seviyesi",
    ["sound.option.occlusion"] = "Ses engelleme",
    ["sound.option.occlusionStrength"] = "Engelleme gücü",
    ["sound.option.smoothing"] = "Ses kısılma hızı",
    ["sound.option.tickRate"] = "Güncelleme hızı",
    ["sound.option.muteUnfocused"] = "Sekme dışındayken sessize al",
})
