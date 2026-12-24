if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["ammohud.category.interface"] = "Oberfläche",
    ["ammohud.option.enabled"] = "Munitionsanzeige",
    ["ammohud.option.scale"] = "Skalierung der Munitionsanzeige",
    ["ammohud.clip"] = "MAG. {1}",
    ["ammohud.reserve"] = "RES. {1}",
})
