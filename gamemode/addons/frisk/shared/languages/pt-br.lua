if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["frisk.action.search.label"] = "Revistar",
    ["frisk.action.search.description"] = "Vasculhe o que a pessoa está carregando",
    ["frisk.error.search"] = "Algo deu errado ao revistar.",
    ["frisk.interaction.searching"] = "Revistando...",
    ["frisk.notice.searched"] = "Alguém está revistando você.",
    ["frisk.refuse.default"] = "Você não pode revistar a pessoa.",
    ["frisk.refuse.deposit"] = "Você não pode colocar nada nela.",
    ["frisk.refuse.far"] = "Você está longe demais.",
    ["frisk.refuse.issued"] = "Equipamento fornecido não pode ser pego.",
    ["frisk.refuse.notrestrained"] = "A pessoa não está contida.",
    ["frisk.refuse.now"] = "Você não pode fazer isso agora.",
    ["frisk.refuse.restrained"] = "Você não pode fazer isso sob contenção.",
    ["frisk.refuse.take"] = "Isso não pode ser tirado dela.",
    ["frisk.storage.name"] = "Pertences",
    ["frisk.storage.title"] = "PERTENCES",
    ["frisk.subject.label"] = "Revistando",
    ["frisk.subject.note"] = "Estes itens ainda estão com a pessoa, não com você. Arraste um deles para o seu inventário para pegá-lo.",
    ["frisk.subject.unknown"] = "Desconhecido",
    ["frisk.uncuff.default"] = "Você não pode tirar as algemas da pessoa.",
    ["frisk.uncuff.notcuffed"] = "A pessoa não está algemada.",
})
