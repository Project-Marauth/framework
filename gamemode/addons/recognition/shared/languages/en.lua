if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["recognition.name.someone"] = "Someone",
    ["recognition.name.somebody"] = "Somebody",
    ["recognition.name.unrecognized"] = "Unrecognized",
    ["recognition.notice.introduced"] = "{1} introduced themselves to you.",
    ["recognition.result.introduced"] = "You introduced yourself to {1}.",
    ["recognition.result.title"] = "Introduced",
})
