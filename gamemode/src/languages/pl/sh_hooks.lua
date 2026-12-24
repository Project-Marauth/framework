if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["hooks.use.door.open"] = "Otwórz drzwi",
    ["hooks.use.door.locked"] = "Otwórz drzwi (zablokowane)",
    ["hooks.nameplate.unknown"] = "Nieznany",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
