if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["autowalk.category.gameplay"] = "Oynanış",
    ["autowalk.option.enabled"] = "Yazarken Otomatik Yürü",
    ["autowalk.option.keep"] = "Sohbetten Sonra Otomatik Yürüme Sürer",
    ["autowalk.option.modifiers"] = "Otomatik Yürüme Koşu / Çömelmeyi Tutar",
    ["autowalk.option.anykey"] = "Otomatik Yürüme Herhangi Bir Tuşta Durur",
})
