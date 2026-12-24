if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["reload.refreshed.server"] = "Server-side Lua refreshed.",
    ["reload.refreshed.client"] = "Client-side Lua refreshed.",
})
