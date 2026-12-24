if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["performance.category.interface"] = "Interface",
    ["performance.option.offer"] = "Oferecer modo de desempenho",
    ["performance.option.offer.description"] = "Sugerir configurações mais leves quando o jogo continuar rodando devagar.",
    ["performance.list.and"] = "{1} e {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Taxa de quadros baixa",
    ["performance.offer.body"] = "Seu jogo vem rodando em cerca de {1} quadros por segundo. O modo de desempenho reduz o que mais custa para computadores mais lentos: {2}. Você pode alterar qualquer item depois em Configurações no menu F1.",
    ["performance.offer.keep"] = "Manter minhas configurações",
    ["performance.offer.accept"] = "Usar modo de desempenho",
    ["performance.notice.later"] = "O modo de desempenho pode ser ativado depois em Configurações no menu F1.",
    ["performance.notice.on"] = "O modo de desempenho está ativado. Altere qualquer item em Configurações no menu F1.",
})
