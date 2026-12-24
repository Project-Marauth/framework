if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["whitelist.blacklist.plain"] = "你已被列入该{1}的黑名单。",
    ["whitelist.blacklist.reason"] = "你已被列入该{1}的黑名单：{2}",
    ["whitelist.blacklist.scope"] = "无效的范围",
    ["whitelist.blacklist.steamid"] = "无效的 steamid",
    ["whitelist.blacklist.target"] = "无效的目标",
    ["whitelist.denied.class"] = "你不在该职业的白名单中。",
    ["whitelist.denied.faction"] = "你不在该阵营的白名单中。",
    ["whitelist.kind.class"] = "职业",
    ["whitelist.kind.faction"] = "阵营",
    ["whitelist.revoked"] = "你在此身份上的白名单已被撤销。你已被送回默认身份。",
})
