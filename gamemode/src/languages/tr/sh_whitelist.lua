if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["whitelist.blacklist.plain"] = "Bu {1} için kara listedesiniz.",
    ["whitelist.blacklist.reason"] = "Bu {1} için kara listedesiniz: {2}",
    ["whitelist.blacklist.scope"] = "geçersiz kapsam",
    ["whitelist.blacklist.steamid"] = "geçersiz SteamID",
    ["whitelist.blacklist.target"] = "geçersiz hedef",
    ["whitelist.denied.class"] = "Bu sınıf için beyaz listede değilsiniz.",
    ["whitelist.denied.faction"] = "Bu fraksiyon için beyaz listede değilsiniz.",
    ["whitelist.kind.class"] = "sınıf",
    ["whitelist.kind.faction"] = "fraksiyon",
    ["whitelist.revoked"] = "Bu rol için beyaz listeniz iptal edildi. Varsayılan rolünüze geri döndürüldünüz.",
})
