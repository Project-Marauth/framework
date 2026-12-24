if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["reload.refreshed.server"] = "Lua do servidor atualizado.",
    ["reload.refreshed.client"] = "Lua do cliente atualizado.",
})
