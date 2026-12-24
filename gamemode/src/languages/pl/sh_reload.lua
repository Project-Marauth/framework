if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["reload.refreshed.server"] = "Odświeżono Lua po stronie serwera.",
    ["reload.refreshed.client"] = "Odświeżono Lua po stronie klienta.",
})
