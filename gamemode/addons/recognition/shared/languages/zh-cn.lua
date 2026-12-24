if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["recognition.name.someone"] = "某人",
    ["recognition.name.somebody"] = "某人",
    ["recognition.name.unrecognized"] = "未认出",
    ["recognition.notice.introduced"] = "{1} 向你做了自我介绍。",
    ["recognition.result.introduced"] = "你向 {1} 做了自我介绍。",
    ["recognition.result.title"] = "已自我介绍",
})
