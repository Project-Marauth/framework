if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["help.tab.title"] = "Довідка",
    ["help.tab.description"] = "Зв'язуйтеся з персоналом через звернення до підтримки та переглядайте посібники сервера, голосові репліки й титри.",
    ["help.empty.title"] = "Сторінок довідки немає",
    ["help.empty.body"] = "Сторінки з'являться тут, щойно фреймворк або схема їх зареєструють.",
})
