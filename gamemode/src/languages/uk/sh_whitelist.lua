if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["whitelist.blacklist.plain"] = "Вас занесено до чорного списку для {1}.",
    ["whitelist.blacklist.reason"] = "Вас занесено до чорного списку для {1}: {2}",
    ["whitelist.blacklist.scope"] = "некоректна область",
    ["whitelist.blacklist.steamid"] = "некоректний steamid",
    ["whitelist.blacklist.target"] = "некоректна ціль",
    ["whitelist.denied.class"] = "Вас немає в білому списку для цього класу.",
    ["whitelist.denied.faction"] = "Вас немає в білому списку для цієї фракції.",
    ["whitelist.kind.class"] = "класу",
    ["whitelist.kind.faction"] = "фракції",
    ["whitelist.revoked"] = "Ваш доступ до цієї ролі за білим списком скасовано. Вас повернуто до типової ролі.",
})
