if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["recognition.name.someone"] = "Birisi",
    ["recognition.name.somebody"] = "Birisi",
    ["recognition.name.unrecognized"] = "Tanınmayan",
    ["recognition.notice.introduced"] = "{1} kendini size tanıttı.",
    ["recognition.result.introduced"] = "{1} kişisine kendinizi tanıttınız.",
    ["recognition.result.title"] = "Tanıştırıldı",
})
