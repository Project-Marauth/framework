if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["reload.refreshed.server"] = "服务端 Lua 已刷新。",
    ["reload.refreshed.client"] = "客户端 Lua 已刷新。",
})
