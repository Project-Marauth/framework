if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["notifications.type.notice"] = "Avviso",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Attenzione",
    ["notifications.type.tip"] = "Suggerimento",
    ["notifications.type.success"] = "Successo",
    ["notifications.type.alert"] = "Allerta",
    ["notifications.type.error"] = "Errore",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
