if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["spawn.title"] = "Doğma noktası seçin",
    ["spawn.zone.count.one"] = "{1} konum",
    ["spawn.zone.count.other"] = "{1} konum",
    ["spawn.noZones.faction"] = "Fraksiyonunuzun {1} üzerinde doğma bölgesi yok.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Bu komutu çalıştırma yetkiniz yok.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] hedef oyuncu bulunamadı.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} için {2} üzerinde doğma bölgesi yok.",
    ["spawn.refuse.expired"] = "Doğma noktası seçiminizin süresi doldu.",
    ["spawn.refuse.noLongerCurrent"] = "Bu doğma noktası seçimi artık geçerli değil.",
    ["spawn.refuse.malformed"] = "Bozuk doğma noktası seçimi.",
    ["spawn.refuse.notPlaying"] = "Bir karakter oynamıyorsunuz.",
    ["spawn.refuse.notAvailable"] = "Bu doğma noktası size açık değil.",
    ["spawn.refuse.unresolved"] = "Bu doğma noktası çözümlenemedi.",
    ["spawn.chosen"] = "Sizin için bir doğma noktası seçildi.",
})
