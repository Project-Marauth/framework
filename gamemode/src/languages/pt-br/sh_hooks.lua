if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["hooks.use.door.open"] = "Abrir porta",
    ["hooks.use.door.locked"] = "Abrir porta (trancada)",
    ["hooks.nameplate.unknown"] = "Desconhecido",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
