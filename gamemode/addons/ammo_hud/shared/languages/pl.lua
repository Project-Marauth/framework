if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["ammohud.category.interface"] = "Interfejs",
    ["ammohud.option.enabled"] = "Licznik amunicji",
    ["ammohud.option.scale"] = "Skala licznika amunicji",
    ["ammohud.clip"] = "MAG. {1}",
    ["ammohud.reserve"] = "ZAP. {1}",
})
