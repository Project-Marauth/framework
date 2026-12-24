if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["whitelist.blacklist.plain"] = "Vous êtes sur liste noire pour cette {1}.",
    ["whitelist.blacklist.reason"] = "Vous êtes sur liste noire pour cette {1} : {2}",
    ["whitelist.blacklist.scope"] = "portée invalide",
    ["whitelist.blacklist.steamid"] = "SteamID invalide",
    ["whitelist.blacklist.target"] = "cible invalide",
    ["whitelist.denied.class"] = "Vous ne figurez pas sur la liste blanche de cette classe.",
    ["whitelist.denied.faction"] = "Vous ne figurez pas sur la liste blanche de cette faction.",
    ["whitelist.kind.class"] = "classe",
    ["whitelist.kind.faction"] = "faction",
    ["whitelist.revoked"] = "Votre accès sur liste blanche à ce rôle a été révoqué. Vous avez été renvoyé à votre rôle par défaut.",
})
