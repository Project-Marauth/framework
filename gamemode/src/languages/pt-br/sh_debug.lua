if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["debug.category"] = "Debug",
    ["debug.option.toolDescription"] = "Mostra esta seção de debug quando a ferramenta ou o recurso dela estiver ativo.",
    ["debug.option.developerDescription"] = "Mostra esta seção de debug enquanto o modo desenvolvedor estiver ativado (developer 1).",
})
