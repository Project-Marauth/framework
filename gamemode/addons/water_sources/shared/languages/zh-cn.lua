if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["watersources.editor.label"] = "水源",
    ["watersources.field.clean"] = "干净的水",
    ["watersources.field.hitbox.min"] = "碰撞盒最小值",
    ["watersources.field.hitbox.max"] = "碰撞盒最大值",
    ["watersources.interaction.drinking"] = "饮用中……",
    ["watersources.interaction.filling"] = "装水中……",
    ["watersources.refuse.busy"] = "你正忙。",
    ["watersources.refuse.fill"] = "你无法装满那个。",
    ["watersources.refuse.none"] = "那里没有水。",
    ["watersources.refuse.nothing"] = "你没有可以装的东西。",
    ["watersources.refuse.now"] = "你现在无法做这件事。",
    ["watersources.refuse.room"] = "你没有空间放装满水的容器。",
    ["watersources.use.drink"] = "饮用",
    ["watersources.use.drinkdirty"] = "饮用脏水",
    ["watersources.use.fill"] = "装满容器",
    ["watersources.validate.limit"] = "水源的碰撞盒最多只能距其原点 {1} 个单位。",
    ["watersources.validate.order"] = "水源碰撞盒的最小值必须始终小于最大值。",
    ["watersources.validate.scale"] = "请调整水源碰撞盒的尺寸，而不是对其缩放。",
})
