if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["autowalk.category.gameplay"] = "Jugabilidad",
    ["autowalk.option.enabled"] = "Caminar automáticamente al escribir",
    ["autowalk.option.keep"] = "El caminar automático continúa tras el chat",
    ["autowalk.option.modifiers"] = "Caminar automático mantiene Correr / Agacharse",
    ["autowalk.option.anykey"] = "Caminar automático se detiene con cualquier tecla",
})
