if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["notifications.type.notice"] = "Bildirim",
    ["notifications.type.info"] = "Bilgi",
    ["notifications.type.warning"] = "Uyarı",
    ["notifications.type.tip"] = "İpucu",
    ["notifications.type.success"] = "Başarılı",
    ["notifications.type.alert"] = "Alarm",
    ["notifications.type.error"] = "Hata",
    ["notifications.type.admin"] = "Yönetici",
    ["notifications.type.push"] = "Anlık",
})
