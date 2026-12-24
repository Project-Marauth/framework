if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["hooks.use.door.open"] = "Ouvrir la porte",
    ["hooks.use.door.locked"] = "Ouvrir la porte (verrouillée)",
    ["hooks.nameplate.unknown"] = "Inconnu",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
