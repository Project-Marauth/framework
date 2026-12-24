if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["recognition.name.someone"] = "Ktoś",
    ["recognition.name.somebody"] = "Ktoś",
    ["recognition.name.unrecognized"] = "Nierozpoznany",
    ["recognition.notice.introduced"] = "{1} przedstawił się tobie.",
    ["recognition.result.introduced"] = "Przedstawiono się {1}.",
    ["recognition.result.title"] = "Przedstawiono",
})
