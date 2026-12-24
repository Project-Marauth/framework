if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["frisk.action.search.label"] = "Przeszukaj",
    ["frisk.action.search.description"] = "Przejrzyj to, co mają przy sobie",
    ["frisk.error.search"] = "Coś poszło nie tak podczas ich przeszukiwania.",
    ["frisk.interaction.searching"] = "Przeszukiwanie...",
    ["frisk.notice.searched"] = "Ktoś cię przeszukuje.",
    ["frisk.refuse.default"] = "Nie możesz ich przeszukać.",
    ["frisk.refuse.deposit"] = "Nie możesz nic na nich położyć.",
    ["frisk.refuse.far"] = "Za daleko.",
    ["frisk.refuse.issued"] = "Wydanego sprzętu nie można zabrać.",
    ["frisk.refuse.notrestrained"] = "Nie są skrępowani.",
    ["frisk.refuse.now"] = "Nie możesz teraz tego zrobić.",
    ["frisk.refuse.restrained"] = "Nie można tego zrobić, będąc skrępowanym.",
    ["frisk.refuse.take"] = "Tego nie można im zabrać.",
    ["frisk.storage.name"] = "Rzeczy osobiste",
    ["frisk.storage.title"] = "RZECZY OSOBISTE",
    ["frisk.subject.label"] = "Przeszukiwanie",
    ["frisk.subject.note"] = "Te przedmioty wciąż są przy nich, nie przy tobie. Przeciągnij jeden do ekwipunku, aby go zabrać.",
    ["frisk.subject.unknown"] = "Nieznany",
    ["frisk.uncuff.default"] = "Nie możesz ich rozkuć.",
    ["frisk.uncuff.notcuffed"] = "Nie są skuci.",
})
