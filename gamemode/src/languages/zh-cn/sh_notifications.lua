if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["notifications.type.notice"] = "通知",
    ["notifications.type.info"] = "信息",
    ["notifications.type.warning"] = "警告",
    ["notifications.type.tip"] = "提示",
    ["notifications.type.success"] = "成功",
    ["notifications.type.alert"] = "警报",
    ["notifications.type.error"] = "错误",
    ["notifications.type.admin"] = "管理",
    ["notifications.type.push"] = "推送",
})
