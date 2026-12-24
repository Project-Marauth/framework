if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["recognition.name.someone"] = "Хтось",
    ["recognition.name.somebody"] = "Хтось",
    ["recognition.name.unrecognized"] = "Не розпізнано",
    ["recognition.notice.introduced"] = "{1} представився вам.",
    ["recognition.result.introduced"] = "Ви представилися {1}.",
    ["recognition.result.title"] = "Знайомство",
})
