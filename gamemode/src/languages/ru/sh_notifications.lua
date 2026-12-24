if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["notifications.type.notice"] = "Уведомление",
    ["notifications.type.info"] = "Информация",
    ["notifications.type.warning"] = "Внимание",
    ["notifications.type.tip"] = "Совет",
    ["notifications.type.success"] = "Успех",
    ["notifications.type.alert"] = "Тревога",
    ["notifications.type.error"] = "Ошибка",
    ["notifications.type.admin"] = "Администрация",
    ["notifications.type.push"] = "Оповещение",
})
