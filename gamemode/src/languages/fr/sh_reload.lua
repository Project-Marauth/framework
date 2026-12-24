if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["reload.refreshed.server"] = "Lua côté serveur rechargé.",
    ["reload.refreshed.client"] = "Lua côté client rechargé.",
})
