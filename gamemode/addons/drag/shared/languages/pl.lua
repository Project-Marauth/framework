if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["drag.action.release.label"] = "Puść",
    ["drag.action.release.description"] = "Przestań ich ciągnąć",
    ["drag.action.start.label"] = "Ciągnij",
    ["drag.action.start.description"] = "Chwyć ich i ciągnij za sobą",
    ["drag.lost.grip"] = "Uchwyt na nich został utracony.",
    ["drag.lost.restraint"] = "Nie są już skrępowani.",
    ["drag.notice.held"] = "Ktoś cię chwycił.",
    ["drag.notice.holding"] = "Naciśnij przeładowanie, aby ich puścić.",
    ["drag.refuse.busy"] = "Ktoś jest już ciągnięty.",
    ["drag.refuse.default"] = "Nie możesz ich ciągnąć.",
    ["drag.refuse.far"] = "Za daleko.",
    ["drag.refuse.held"] = "Ktoś inny ich trzyma.",
    ["drag.refuse.movethem"] = "Nie możesz ich teraz przesunąć.",
    ["drag.refuse.notrestrained"] = "Nie są skrępowani.",
    ["drag.refuse.now"] = "Nie możesz teraz tego zrobić.",
    ["drag.refuse.restrained"] = "Nie można tego zrobić, będąc skrępowanym.",
})
