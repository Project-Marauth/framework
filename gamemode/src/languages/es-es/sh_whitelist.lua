if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["whitelist.blacklist.plain"] = "Estás en la lista negra de esa {1}.",
    ["whitelist.blacklist.reason"] = "Estás en la lista negra de esa {1}: {2}",
    ["whitelist.blacklist.scope"] = "ámbito no válido",
    ["whitelist.blacklist.steamid"] = "steamid no válido",
    ["whitelist.blacklist.target"] = "objetivo no válido",
    ["whitelist.denied.class"] = "No estás en la lista blanca para esa clase.",
    ["whitelist.denied.faction"] = "No estás en la lista blanca para esa facción.",
    ["whitelist.kind.class"] = "clase",
    ["whitelist.kind.faction"] = "facción",
    ["whitelist.revoked"] = "Se ha revocado tu lista blanca para este rol. Has vuelto a tu rol predeterminado.",
})
