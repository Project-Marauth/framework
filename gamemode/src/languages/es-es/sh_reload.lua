if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["reload.refreshed.server"] = "Lua del servidor recargado.",
    ["reload.refreshed.client"] = "Lua del cliente recargado.",
})
