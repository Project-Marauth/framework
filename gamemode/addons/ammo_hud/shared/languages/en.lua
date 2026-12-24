if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["ammohud.category.interface"] = "Interface",
    ["ammohud.option.enabled"] = "Ammo Counter",
    ["ammohud.option.scale"] = "Ammo Counter Scale",
    ["ammohud.clip"] = "MAG. {1}",
    ["ammohud.reserve"] = "RES. {1}",
})
