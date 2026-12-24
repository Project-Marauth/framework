if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["help.tab.title"] = "Помощь",
    ["help.tab.description"] = "Связывайтесь с персоналом через тикеты поддержки и просматривайте руководства сервера, голосовые фразы и титры.",
    ["help.empty.title"] = "Страниц помощи нет",
    ["help.empty.body"] = "Страницы появятся здесь, как только их зарегистрирует фреймворк или схема.",
})
