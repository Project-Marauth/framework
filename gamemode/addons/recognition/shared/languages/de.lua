if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["recognition.name.someone"] = "Jemand",
    ["recognition.name.somebody"] = "Irgendjemand",
    ["recognition.name.unrecognized"] = "Nicht erkannt",
    ["recognition.notice.introduced"] = "{1} hat sich dir vorgestellt.",
    ["recognition.result.introduced"] = "Du hast dich {1} vorgestellt.",
    ["recognition.result.title"] = "Vorgestellt",
})
