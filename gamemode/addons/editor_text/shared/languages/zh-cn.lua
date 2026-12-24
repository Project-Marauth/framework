if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["editortext.command.description"] = "显示或隐藏地图作者在地图中留下的注释。",
    ["editortext.command.name"] = "地图标签",
    ["editortext.hidden"] = "已隐藏地图标签。",
    ["editortext.none"] = "此地图没有标签。",
    ["editortext.option.distance"] = "地图标签显示距离",
    ["editortext.privilege.description"] = "查看地图作者在地图中留下的注释。",
    ["editortext.privilege.name"] = "查看地图标签",
    ["editortext.shown"] = "已显示地图标签。",
})
