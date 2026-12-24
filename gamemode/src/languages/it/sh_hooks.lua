if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["hooks.use.door.open"] = "Apri porta",
    ["hooks.use.door.locked"] = "Apri porta (bloccata)",
    ["hooks.nameplate.unknown"] = "Sconosciuto",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
