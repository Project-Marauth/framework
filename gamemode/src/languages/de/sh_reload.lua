if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["reload.refreshed.server"] = "Serverseitiges Lua neu geladen.",
    ["reload.refreshed.client"] = "Clientseitiges Lua neu geladen.",
})
