if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["performance.category.interface"] = "界面",
    ["performance.option.offer"] = "提供性能模式",
    ["performance.option.offer.description"] = "游戏持续运行缓慢时，建议使用更轻量的设置。",
    ["performance.list.and"] = "{1}和{2}",
    ["performance.list.comma"] = "{1}、{2}",
    ["performance.offer.title"] = "帧率较低",
    ["performance.offer.body"] = "你的游戏目前约为每秒 {1} 帧。性能模式会降低较慢电脑负担最重的设置：{2}。之后你可以在 F1 菜单的“设置”中更改其中任何一项。",
    ["performance.offer.keep"] = "保留我的设置",
    ["performance.offer.accept"] = "使用性能模式",
    ["performance.notice.later"] = "之后可在 F1 菜单的“设置”中开启性能模式。",
    ["performance.notice.on"] = "性能模式已开启。你可以在 F1 菜单的“设置”中更改其中任何一项。",
})
