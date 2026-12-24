if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["items.base.ammo.name"] = "弹药",
    ["items.base.ammo.description"] = "一盒弹药。",
    ["items.base.food.name"] = "食物",
    ["items.base.food.description"] = "能吃的东西。",
    ["items.base.medical.name"] = "医疗用品",
    ["items.base.medical.description"] = "野外医疗用品。",
    ["items.action.loading"] = "加载中……",
    ["items.action.consuming"] = "消耗中……",
    ["items.action.treating"] = "处理中……",
})
