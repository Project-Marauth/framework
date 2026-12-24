if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["notifications.type.notice"] = "Uwaga",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Ostrzeżenie",
    ["notifications.type.tip"] = "Wskazówka",
    ["notifications.type.success"] = "Sukces",
    ["notifications.type.alert"] = "Alarm",
    ["notifications.type.error"] = "Błąd",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
