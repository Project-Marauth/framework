if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["recognition.name.someone"] = "Кто-то",
    ["recognition.name.somebody"] = "Кто-то",
    ["recognition.name.unrecognized"] = "Не распознано",
    ["recognition.notice.introduced"] = "Вы познакомились: {1}.",
    ["recognition.result.introduced"] = "Вы представились: {1}.",
    ["recognition.result.title"] = "Знакомство",
})
