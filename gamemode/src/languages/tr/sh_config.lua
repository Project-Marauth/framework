if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["config.intro.line.welcome"] = "[b]Marauth[/b] çerçevesine hoş geldiniz.",
    ["config.intro.line.story"] = "Yeni bir hikaye başlıyor...",
    ["config.dossier.subject"] = "KONU",
    ["config.dossier.location"] = "KONUM",
    ["config.dossier.status"] = "DURUM",
    ["config.dossier.pending"] = "Beklemede",
    ["config.access.not_listed"] = "Hoş geldiniz ve sunucuya gösterdiğiniz ilgi için teşekkürler!\n\nŞu anda kapalı bir oyun testi yürütüyoruz; bu yüzden yalnızca davet edilen test kullanıcıları katılabilir ve hesabınız henüz listede değil.\n\nKatılmak isterseniz web sitemizden başvurabilir ya da Discord'umuzda sorabilirsiniz. Sunucunun herkese ne zaman açılacağını da orada duyuruyoruz.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Tekrar hoş geldiniz ve testlere yardımcı olduğunuz için teşekkürler!\n\nOyun testi erişiminiz sunucu saatine göre {expiry} tarihinde sona erdi; bu yüzden şimdilik oynayamazsınız. Karakterleriniz ve ilerlemeniz korunuyor, sizi bekliyor olacak.\n\nTestlere devam etmek isterseniz web sitemizden ya da Discord'umuzdan erişiminizin yenilenmesini isteyin.\n\n{url}",
    ["config.access.denied"] = "Hesabınızın bu sunucuya erişimi reddedildi.\n\nNeden: {reason}\n\nBunun bir hata olduğunu düşünüyorsanız ya da konuşmak isterseniz web sitemizden ya da Discord'umuzdan yönetim ekibimizle iletişime geçin.\n\n{url}",
    ["config.access.not_ready"] = "Katıldığınız için teşekkürler! Sunucu hâlâ başlatılıyor ve oyuncuları içeri almaya henüz tam hazır değil.\n\nBu genellikle bir dakikadan kısa sürer. Lütfen bir süre bekleyin, ardından yeniden bağlanın.\n\nBu durum devam ederse web sitemizden ya da Discord'umuzdan bize bildirin.\n\n{url}",
    ["config.ban.banned"] = "Bu sunucudan {expiry} tarihine kadar yasaklandınız. Neden: {reason} {url}",
    ["config.ban.device"] = "Bu makine bu sunucudan yasaklandı. Neden: {reason} {url}",
    ["config.ban.ip"] = "Adresiniz bu sunucudan yasaklandı. Neden: {reason} {url}",
    ["config.moderation.kick"] = "Yetkililer tarafından sunucudan atıldınız. Neden: {reason}",
    ["config.workshop.kick"] = "Gerekli sunucu içeriğiniz eksik. %s adresindeki Workshop koleksiyonuna abone olun, ardından yeniden bağlanın.\nKoleksiyona zaten sahipseniz tüm eklentilerin etkin olduğundan emin olun.",
})
