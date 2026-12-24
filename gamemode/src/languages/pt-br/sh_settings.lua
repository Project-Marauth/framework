if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["settings.title"] = "Configurações",
    ["settings.description"] = "Ajuste seus controles, áudio e preferências de interface.",
    ["settings.hint.keybind"] = "Clique e depois pressione uma tecla, um botão do mouse ou gire a roda para vincular. Clique com o botão direito para restaurar o padrão.",
    ["settings.hint.listening"] = "Pressione uma tecla, um botão do mouse ou gire a roda para vincular. Esc ou um clique em outro lugar cancela.",
    ["settings.hint.slider"] = "Arraste para ajustar. Clique no número para digitar um valor exato.",
    ["settings.hint.search"] = "Corresponde a nomes de configurações, categorias e descrições; todas as palavras precisam aparecer. Esc limpa a busca.",
    ["settings.count.one"] = "{1} configuração",
    ["settings.count.other"] = "{1} configurações",
    ["settings.search"] = "Buscar",
    ["settings.search.placeholder"] = "Buscar configurações",
    ["settings.search.clear"] = "Limpar",
    ["settings.search.clear.tip"] = "Limpar busca",
    ["settings.search.results"] = "Resultados",
    ["settings.search.showing"] = "Mostrando {1} de {2}.",
    ["settings.search.empty.title"] = "Nenhuma configuração correspondente",
    ["settings.search.empty.body"] = "Nada corresponde a essa busca. Tente outra palavra ou limpe a busca.",
    ["settings.empty.title"] = "Nenhuma configuração",
    ["settings.empty.body"] = "Não há nada para alterar aqui ainda. As configurações aparecem quando o framework ou o servidor adicionam alguma.",
})
