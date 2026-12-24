if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["notifications.type.notice"] = "Aviso",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Advertencia",
    ["notifications.type.tip"] = "Consejo",
    ["notifications.type.success"] = "Éxito",
    ["notifications.type.alert"] = "Alerta",
    ["notifications.type.error"] = "Error",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
