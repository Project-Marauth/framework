if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["ammohud.category.interface"] = "Interface",
    ["ammohud.option.enabled"] = "Compteur de munitions",
    ["ammohud.option.scale"] = "Échelle du compteur de munitions",
    ["ammohud.clip"] = "CHARG. {1}",
    ["ammohud.reserve"] = "RÉS. {1}",
})
