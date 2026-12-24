if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["edges.category.interface"] = "Interfaz",
    ["edges.option.enabled"] = "Suavizar esquinas duras",
    ["edges.option.enabled.description"] = "Sombrea las esquinas afiladas de los edificios como si estuvieran ligeramente redondeadas. Necesita GShader y consume mucho rendimiento en equipos lentos.",
    ["edges.option.radius"] = "Redondez de las esquinas",
    ["edges.option.radius.description"] = "Anchura de la parte redondeada de una esquina, en unidades.",
    ["edges.option.strength"] = "Intensidad del suavizado de esquinas",
    ["edges.option.highlight"] = "Brillo de las esquinas",
    ["edges.option.highlight.description"] = "Cuánta luz capta una esquina redondeada.",
    ["edges.performance"] = "el suavizado de las esquinas duras",
})
