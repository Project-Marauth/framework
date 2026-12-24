if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["recognition.name.someone"] = "Alguien",
    ["recognition.name.somebody"] = "Alguien",
    ["recognition.name.unrecognized"] = "No reconocido",
    ["recognition.notice.introduced"] = "{1} se ha presentado ante ti.",
    ["recognition.result.introduced"] = "Te has presentado ante {1}.",
    ["recognition.result.title"] = "Presentado",
})
