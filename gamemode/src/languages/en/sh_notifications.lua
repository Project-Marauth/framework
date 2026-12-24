if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["notifications.type.notice"] = "Notice",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Warning",
    ["notifications.type.tip"] = "Tip",
    ["notifications.type.success"] = "Success",
    ["notifications.type.alert"] = "Alert",
    ["notifications.type.error"] = "Error",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
