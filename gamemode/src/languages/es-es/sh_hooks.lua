if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["hooks.use.door.open"] = "Abrir puerta",
    ["hooks.use.door.locked"] = "Abrir puerta (bloqueada)",
    ["hooks.nameplate.unknown"] = "Desconocido",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
