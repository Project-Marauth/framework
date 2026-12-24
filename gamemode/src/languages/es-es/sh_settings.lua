if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["settings.title"] = "Ajustes",
    ["settings.description"] = "Ajusta tus controles, el audio y las preferencias de la interfaz.",
    ["settings.hint.keybind"] = "Haz clic y luego pulsa una tecla, un botón del ratón o gira la rueda para asignarla. El clic derecho restaura el valor predeterminado.",
    ["settings.hint.listening"] = "Pulsa una tecla, un botón del ratón o gira la rueda para asignarla. Escape o un clic en otro lugar cancela.",
    ["settings.hint.slider"] = "Arrastra para ajustar. Haz clic en el número para escribir un valor exacto.",
    ["settings.hint.search"] = "Coincide con los nombres de los ajustes, las categorías y las descripciones; tiene que aparecer cada palabra. Escape borra la búsqueda.",
    ["settings.count.one"] = "{1} ajuste",
    ["settings.count.other"] = "{1} ajustes",
    ["settings.search"] = "Buscar",
    ["settings.search.placeholder"] = "Buscar ajustes",
    ["settings.search.clear"] = "Borrar",
    ["settings.search.clear.tip"] = "Borrar búsqueda",
    ["settings.search.results"] = "Resultados",
    ["settings.search.showing"] = "Mostrando {1} de {2}.",
    ["settings.search.empty.title"] = "No hay ajustes coincidentes",
    ["settings.search.empty.body"] = "Nada coincide con esa búsqueda. Prueba otra palabra o borra la búsqueda.",
    ["settings.empty.title"] = "No hay ajustes",
    ["settings.empty.body"] = "Todavía no hay nada que cambiar aquí. Los ajustes aparecen cuando el framework o el servidor añaden algunos.",
})
