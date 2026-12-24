if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["hooks.use.door.open"] = "开门",
    ["hooks.use.door.locked"] = "开门（已上锁）",
    ["hooks.nameplate.unknown"] = "未知",
    ["hooks.marker.framework"] = "框架 {1}",
    ["hooks.marker.versions"] = "框架 {1}   架构 {2}",
})
