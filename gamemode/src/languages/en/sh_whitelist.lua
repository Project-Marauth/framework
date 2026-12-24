if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["whitelist.blacklist.plain"] = "You are blacklisted from that {1}.",
    ["whitelist.blacklist.reason"] = "You are blacklisted from that {1}: {2}",
    ["whitelist.blacklist.scope"] = "invalid scope",
    ["whitelist.blacklist.steamid"] = "invalid steamid",
    ["whitelist.blacklist.target"] = "invalid target",
    ["whitelist.denied.class"] = "You are not whitelisted for that class.",
    ["whitelist.denied.faction"] = "You are not whitelisted for that faction.",
    ["whitelist.kind.class"] = "class",
    ["whitelist.kind.faction"] = "faction",
    ["whitelist.revoked"] = "Your whitelist for this role was revoked. You have been returned to your default role.",
})
