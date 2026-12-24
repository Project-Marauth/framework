if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["editortext.command.description"] = "Mostra ou oculta as notas que os mappers deixaram no mapa.",
    ["editortext.command.name"] = "Etiquetas do mapa",
    ["editortext.hidden"] = "Etiquetas do mapa ocultas.",
    ["editortext.none"] = "Este mapa não tem etiquetas.",
    ["editortext.option.distance"] = "Distância das etiquetas do mapa",
    ["editortext.privilege.description"] = "Ver as notas que os mappers deixaram no mapa.",
    ["editortext.privilege.name"] = "Ver etiquetas do mapa",
    ["editortext.shown"] = "Etiquetas do mapa visíveis.",
})
