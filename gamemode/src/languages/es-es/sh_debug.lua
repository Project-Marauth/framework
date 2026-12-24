if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["debug.category"] = "Depuración",
    ["debug.option.toolDescription"] = "Muestra esta sección de depuración cuando su herramienta o función esté activa.",
    ["debug.option.developerDescription"] = "Muestra esta sección de depuración mientras el modo desarrollador esté activado (developer 1).",
})
