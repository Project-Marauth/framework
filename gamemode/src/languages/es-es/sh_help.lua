if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["help.tab.title"] = "Ayuda",
    ["help.tab.description"] = "Contacta con el staff mediante tickets de soporte, y consulta las guías del servidor, las líneas de voz y los créditos.",
    ["help.empty.title"] = "No hay páginas de ayuda",
    ["help.empty.body"] = "Las páginas aparecen aquí cuando el framework o el esquema las registran.",
})
