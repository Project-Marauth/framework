if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["performance.category.interface"] = "Arayüz",
    ["performance.option.offer"] = "Performans Modunu Öner",
    ["performance.option.offer.description"] = "Oyun yavaş çalışmaya devam ettiğinde daha hafif ayarlar öner.",
    ["performance.list.and"] = "{1} ve {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Düşük kare hızı",
    ["performance.offer.body"] = "Oyununuz yaklaşık saniyede {1} kare hızında çalışıyor. Performans modu, yavaş bilgisayarları en çok zorlayanları kısar: {2}. Bunların hepsini daha sonra F1 menüsündeki Ayarlar altında değiştirebilirsiniz.",
    ["performance.offer.keep"] = "Ayarlarımı koru",
    ["performance.offer.accept"] = "Performans modunu kullan",
    ["performance.notice.later"] = "Performans modu daha sonra F1 menüsündeki Ayarlar altından açılabilir.",
    ["performance.notice.on"] = "Performans modu açık. Bunların hepsini F1 menüsündeki Ayarlar altından değiştirebilirsiniz.",
})
