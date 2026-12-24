if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["pac.category.appearance"] = "外观",
    ["pac.option.enabled"] = "装饰部件",
    ["pac.option.firstPerson"] = "第一人称中显示自己的部件",
})
