if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["notifications.type.notice"] = "Повідомлення",
    ["notifications.type.info"] = "Інфо",
    ["notifications.type.warning"] = "Попередження",
    ["notifications.type.tip"] = "Порада",
    ["notifications.type.success"] = "Успіх",
    ["notifications.type.alert"] = "Тривога",
    ["notifications.type.error"] = "Помилка",
    ["notifications.type.admin"] = "Адмін",
    ["notifications.type.push"] = "Сповіщення",
})
