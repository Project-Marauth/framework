if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["reload.refreshed.server"] = "Серверний Lua оновлено.",
    ["reload.refreshed.client"] = "Клієнтський Lua оновлено.",
})
