if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["debug.category"] = "调试",
    ["debug.option.toolDescription"] = "当其工具或功能处于激活状态时，显示此调试分区。",
    ["debug.option.developerDescription"] = "在开发者模式开启（developer 1）时显示此调试分区。",
})
