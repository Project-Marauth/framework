if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["reload.refreshed.server"] = "Sunucu tarafı Lua yenilendi.",
    ["reload.refreshed.client"] = "İstemci tarafı Lua yenilendi.",
})
