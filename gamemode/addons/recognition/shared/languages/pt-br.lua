if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["recognition.name.someone"] = "Alguém",
    ["recognition.name.somebody"] = "Alguém",
    ["recognition.name.unrecognized"] = "Não reconhecido",
    ["recognition.notice.introduced"] = "{1} se apresentou a você.",
    ["recognition.result.introduced"] = "Você se apresentou a {1}.",
    ["recognition.result.title"] = "Apresentado",
})
