if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["notifications.type.notice"] = "Hinweis",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Warnung",
    ["notifications.type.tip"] = "Tipp",
    ["notifications.type.success"] = "Erfolg",
    ["notifications.type.alert"] = "Alarm",
    ["notifications.type.error"] = "Fehler",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
