if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["reload.refreshed.server"] = "Серверный Lua обновлён.",
    ["reload.refreshed.client"] = "Клиентский Lua обновлён.",
})
