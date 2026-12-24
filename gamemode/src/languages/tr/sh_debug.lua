if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["debug.category"] = "Hata ayıklama",
    ["debug.option.toolDescription"] = "Aracı ya da özelliği etkin olduğunda bu hata ayıklama bölümünü göster.",
    ["debug.option.developerDescription"] = "Geliştirici modu açıkken (developer 1) bu hata ayıklama bölümünü göster.",
})
