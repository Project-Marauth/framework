if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["whitelist.blacklist.plain"] = "Du stehst auf der Blacklist für diese {1}.",
    ["whitelist.blacklist.reason"] = "Du stehst auf der Blacklist für diese {1}: {2}",
    ["whitelist.blacklist.scope"] = "ungültiger Geltungsbereich",
    ["whitelist.blacklist.steamid"] = "ungültige SteamID",
    ["whitelist.blacklist.target"] = "ungültiges Ziel",
    ["whitelist.denied.class"] = "Du stehst für diese Klasse nicht auf der Whitelist.",
    ["whitelist.denied.faction"] = "Du stehst für diese Fraktion nicht auf der Whitelist.",
    ["whitelist.kind.class"] = "Klasse",
    ["whitelist.kind.faction"] = "Fraktion",
    ["whitelist.revoked"] = "Deine Whitelist für diese Rolle wurde widerrufen. Du wurdest zu deiner Standardrolle zurückgesetzt.",
})
