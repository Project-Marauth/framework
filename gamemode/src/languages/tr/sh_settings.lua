if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["settings.title"] = "Ayarlar",
    ["settings.description"] = "Denetimlerinizi, ses ve arayüz tercihlerinizi ayarlayın.",
    ["settings.hint.keybind"] = "Tıklayın, ardından atamak için bir tuşa, fare tuşuna basın ya da tekerleği çevirin. Sağ tıklama varsayılanı geri yükler.",
    ["settings.hint.listening"] = "Atamak için bir tuşa, fare tuşuna basın ya da tekerleği çevirin. Escape ya da başka bir yere tıklamak iptal eder.",
    ["settings.hint.slider"] = "Ayarlamak için sürükleyin. Kesin bir değer yazmak için sayıya tıklayın.",
    ["settings.hint.search"] = "Ayar adları, kategoriler ve açıklamalarla eşleşir; her kelimenin geçmesi gerekir. Escape aramayı temizler.",
    ["settings.count.one"] = "{1} ayar",
    ["settings.count.other"] = "{1} ayar",
    ["settings.search"] = "Ara",
    ["settings.search.placeholder"] = "Ayarlarda ara",
    ["settings.search.clear"] = "Temizle",
    ["settings.search.clear.tip"] = "Aramayı temizle",
    ["settings.search.results"] = "Sonuçlar",
    ["settings.search.showing"] = "{2} sonuçtan {1} tanesi gösteriliyor.",
    ["settings.search.empty.title"] = "Eşleşen ayar yok",
    ["settings.search.empty.body"] = "Bu aramayla eşleşen bir şey yok. Başka bir kelime deneyin ya da aramayı temizleyin.",
    ["settings.empty.title"] = "Ayar yok",
    ["settings.empty.body"] = "Burada henüz değiştirilecek bir şey yok. Çerçeve ya da sunucu eklediğinde ayarlar görünür.",
})
