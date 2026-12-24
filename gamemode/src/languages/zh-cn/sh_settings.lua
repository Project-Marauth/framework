if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["settings.title"] = "设置",
    ["settings.description"] = "调整你的操作、音频与界面偏好。",
    ["settings.hint.keybind"] = "点击后按下按键、鼠标按键或转动滚轮即可绑定。右键恢复默认值。",
    ["settings.hint.listening"] = "按下按键、鼠标按键或转动滚轮即可绑定。按 Esc 或点击其他地方即可取消。",
    ["settings.hint.slider"] = "拖动以调整。点击数字可输入精确值。",
    ["settings.hint.search"] = "匹配设置名称、分类和说明；每个词都必须出现。按 Esc 可清除搜索。",
    ["settings.count.one"] = "{1} 项设置",
    ["settings.count.other"] = "{1} 项设置",
    ["settings.search"] = "搜索",
    ["settings.search.placeholder"] = "搜索设置",
    ["settings.search.clear"] = "清除",
    ["settings.search.clear.tip"] = "清除搜索",
    ["settings.search.results"] = "结果",
    ["settings.search.showing"] = "正在显示 {2} 项中的 {1} 项。",
    ["settings.search.empty.title"] = "没有匹配的设置",
    ["settings.search.empty.body"] = "没有内容与此搜索匹配。请尝试其他词，或清除搜索。",
    ["settings.empty.title"] = "没有设置",
    ["settings.empty.body"] = "这里暂时没有可更改的内容。框架或服务器添加设置后，设置会出现在这里。",
})
