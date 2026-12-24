if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["needs.hunger"] = "Açlık",
    ["needs.hunger.fine"] = "Doymuş",
    ["needs.hunger.low"] = "Aç",
    ["needs.hunger.critical"] = "Çok aç",
    ["needs.hunger.empty"] = "Açlıktan ölmek üzere",
    ["needs.thirst"] = "Susuzluk",
    ["needs.thirst.fine"] = "Suyu yerinde",
    ["needs.thirst.low"] = "Susamış",
    ["needs.thirst.critical"] = "Kurumuş",
    ["needs.thirst.empty"] = "Dehidrasyon",
    ["needs.rest"] = "Dinlenme",
    ["needs.rest.fine"] = "Dinlenmiş",
    ["needs.rest.low"] = "Yorgun",
    ["needs.rest.critical"] = "Bitkin",
    ["needs.rest.empty"] = "Uykusuz",
})
