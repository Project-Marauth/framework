if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["editortext.command.description"] = "Muestra u oculta las notas que los mappers dejaron en el mapa.",
    ["editortext.command.name"] = "Etiquetas del mapa",
    ["editortext.hidden"] = "Etiquetas del mapa ocultas.",
    ["editortext.none"] = "Este mapa no tiene etiquetas.",
    ["editortext.option.distance"] = "Distancia de las etiquetas del mapa",
    ["editortext.privilege.description"] = "Ver las notas que los mappers dejaron en el mapa.",
    ["editortext.privilege.name"] = "Ver etiquetas del mapa",
    ["editortext.shown"] = "Etiquetas del mapa visibles.",
})
