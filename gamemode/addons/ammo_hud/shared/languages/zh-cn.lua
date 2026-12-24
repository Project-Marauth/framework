if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["ammohud.category.interface"] = "界面",
    ["ammohud.option.enabled"] = "弹药计数",
    ["ammohud.option.scale"] = "弹药计数缩放",
    ["ammohud.clip"] = "弹匣 {1}",
    ["ammohud.reserve"] = "备弹 {1}",
})
