if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["recognition.name.someone"] = "Qualcuno",
    ["recognition.name.somebody"] = "Qualcuno",
    ["recognition.name.unrecognized"] = "Non riconosciuto",
    ["recognition.notice.introduced"] = "{1} si è presentato a te.",
    ["recognition.result.introduced"] = "Ti sei presentato a {1}.",
    ["recognition.result.title"] = "Presentazione",
})
