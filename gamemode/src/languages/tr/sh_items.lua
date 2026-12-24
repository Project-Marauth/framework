if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["items.base.ammo.name"] = "Mühimmat",
    ["items.base.ammo.description"] = "Bir kutu mühimmat.",
    ["items.base.food.name"] = "Yiyecek",
    ["items.base.food.description"] = "Yenilecek bir şey.",
    ["items.base.medical.name"] = "Tıbbi malzeme",
    ["items.base.medical.description"] = "Saha tıbbı.",
    ["items.action.loading"] = "Yükleniyor...",
    ["items.action.consuming"] = "Tüketiliyor...",
    ["items.action.treating"] = "Tedavi ediliyor...",
})
