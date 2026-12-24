if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["lootvolumes.editor.label"] = "搜刮体积",
    ["lootvolumes.field.profile"] = "搜刮配置",
    ["lootvolumes.field.hitbox.min"] = "碰撞框最小值",
    ["lootvolumes.field.hitbox.max"] = "碰撞框最大值",
    ["lootvolumes.name.default"] = "搜刮体积",
    ["lootvolumes.subtitle.locked"] = "已锁定",
    ["lootvolumes.subtitle.lootable"] = "可搜刮",
    ["lootvolumes.subtitle.noprofile"] = "无搜刮配置",
    ["lootvolumes.subtitle.searched"] = "已搜刮",
    ["lootvolumes.use.forceopen"] = "强行打开",
    ["lootvolumes.use.search"] = "搜刮",
    ["lootvolumes.validate.limit"] = "搜刮体积的碰撞框离其原点最远只能为 {1} 个单位。",
    ["lootvolumes.validate.order"] = "搜刮体积的碰撞框最小值必须小于最大值。",
    ["lootvolumes.validate.scale"] = "请调整搜刮体积的碰撞框大小，而不是缩放它。",
})
