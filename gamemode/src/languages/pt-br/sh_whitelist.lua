if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["whitelist.blacklist.plain"] = "Você está na blacklist dessa {1}.",
    ["whitelist.blacklist.reason"] = "Você está na blacklist dessa {1}: {2}",
    ["whitelist.blacklist.scope"] = "escopo inválido",
    ["whitelist.blacklist.steamid"] = "steamid inválido",
    ["whitelist.blacklist.target"] = "alvo inválido",
    ["whitelist.denied.class"] = "Você não está na whitelist dessa classe.",
    ["whitelist.denied.faction"] = "Você não está na whitelist dessa facção.",
    ["whitelist.kind.class"] = "classe",
    ["whitelist.kind.faction"] = "facção",
    ["whitelist.revoked"] = "Sua whitelist para esta função foi revogada. Você voltou para a sua função padrão.",
})
