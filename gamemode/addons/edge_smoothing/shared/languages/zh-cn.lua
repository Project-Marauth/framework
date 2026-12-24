if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["edges.category.interface"] = "界面",
    ["edges.option.enabled"] = "平滑锐利边角",
    ["edges.option.enabled.description"] = "将建筑的锐利边角渲染得略带圆润。需要 GShader，在较慢的电脑上会明显影响性能。",
    ["edges.option.radius"] = "边角圆度",
    ["edges.option.radius.description"] = "边角圆润部分的宽度（单位）。",
    ["edges.option.strength"] = "边角平滑强度",
    ["edges.option.highlight"] = "边角高光",
    ["edges.option.highlight.description"] = "圆润边角反射光线的程度。",
    ["edges.performance"] = "锐利边角的平滑效果",
})
