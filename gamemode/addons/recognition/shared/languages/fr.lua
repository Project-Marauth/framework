if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["recognition.name.someone"] = "Quelqu'un",
    ["recognition.name.somebody"] = "Quelqu'un",
    ["recognition.name.unrecognized"] = "Non reconnu",
    ["recognition.notice.introduced"] = "{1} s'est présenté à vous.",
    ["recognition.result.introduced"] = "Vous vous êtes présenté à {1}.",
    ["recognition.result.title"] = "Présentation",
})
