if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["edges.category.interface"] = "Arayüz",
    ["edges.option.enabled"] = "Keskin Köşeleri Yumuşat",
    ["edges.option.enabled.description"] = "Binaların keskin köşelerini hafifçe yuvarlatılmış gibi gölgelendirir. GShader gerektirir ve yavaş bilgisayarlarda performansı çok düşürür.",
    ["edges.option.radius"] = "Köşe Yuvarlaklığı",
    ["edges.option.radius.description"] = "Köşenin yuvarlatılmış kısmının birim cinsinden genişliği.",
    ["edges.option.strength"] = "Köşe Yumuşatma Gücü",
    ["edges.option.highlight"] = "Köşe Parlaklığı",
    ["edges.option.highlight.description"] = "Yuvarlatılmış bir köşenin ne kadar ışık yakaladığı.",
    ["edges.performance"] = "keskin köşelerin yumuşatılması",
})
