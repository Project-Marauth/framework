if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["notifications.type.notice"] = "Aviso",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Atenção",
    ["notifications.type.tip"] = "Dica",
    ["notifications.type.success"] = "Sucesso",
    ["notifications.type.alert"] = "Alerta",
    ["notifications.type.error"] = "Erro",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
