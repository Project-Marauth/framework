if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["hooks.use.door.open"] = "Tür öffnen",
    ["hooks.use.door.locked"] = "Tür öffnen (verschlossen)",
    ["hooks.nameplate.unknown"] = "Unbekannt",
    ["hooks.marker.framework"] = "FRAMEWORK {1}",
    ["hooks.marker.versions"] = "FRAMEWORK {1}   SCHEMA {2}",
})
