if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["kit.back"] = "返回",
    ["kit.cancel"] = "取消",
    ["kit.close"] = "关闭",
    ["kit.menu"] = "菜单",
    ["kit.message"] = "消息",
    ["kit.search"] = "搜索",
    ["kit.key.none"] = "无",
    ["kit.key.listening"] = "请按下一个键",
    ["kit.empty.title"] = "这里没有内容",
    ["kit.empty.body"] = "此标签页中没有可供你使用的内容。",
    ["kit.split.empty.title"] = "未选择任何内容",
    ["kit.split.empty.body"] = "从列表中选择一项，即可在此查看。",
    ["kit.age.now"] = "刚刚",
    ["kit.age.minutes"] = "{1} 分钟前",
    ["kit.age.hours"] = "{1} 小时前",
    ["kit.age.days"] = "{1} 天前",
})
