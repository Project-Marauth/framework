if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["whitelist.blacklist.plain"] = "Вы занесены в чёрный список ({1}).",
    ["whitelist.blacklist.reason"] = "Вы занесены в чёрный список ({1}). Причина: {2}",
    ["whitelist.blacklist.scope"] = "некорректная область",
    ["whitelist.blacklist.steamid"] = "некорректный steamid",
    ["whitelist.blacklist.target"] = "некорректная цель",
    ["whitelist.denied.class"] = "У вас нет допуска на этот класс.",
    ["whitelist.denied.faction"] = "У вас нет допуска в эту фракцию.",
    ["whitelist.kind.class"] = "класс",
    ["whitelist.kind.faction"] = "фракция",
    ["whitelist.revoked"] = "Ваш допуск на эту роль отозван. Вас вернули к роли по умолчанию.",
})
