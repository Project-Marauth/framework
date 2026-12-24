if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["whitelist.blacklist.plain"] = "Sei nella blacklist per quella {1}.",
    ["whitelist.blacklist.reason"] = "Sei nella blacklist per quella {1}: {2}",
    ["whitelist.blacklist.scope"] = "ambito non valido",
    ["whitelist.blacklist.steamid"] = "steamid non valido",
    ["whitelist.blacklist.target"] = "bersaglio non valido",
    ["whitelist.denied.class"] = "Non sei autorizzato per quella classe.",
    ["whitelist.denied.faction"] = "Non sei autorizzato per quella fazione.",
    ["whitelist.kind.class"] = "classe",
    ["whitelist.kind.faction"] = "fazione",
    ["whitelist.revoked"] = "La tua autorizzazione per questo ruolo è stata revocata. Sei stato riportato al tuo ruolo predefinito.",
})
