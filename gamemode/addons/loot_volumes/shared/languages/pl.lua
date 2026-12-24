if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["lootvolumes.editor.label"] = "Strefa łupu",
    ["lootvolumes.field.profile"] = "Profil łupu",
    ["lootvolumes.field.hitbox.min"] = "Minimum hitboxa",
    ["lootvolumes.field.hitbox.max"] = "Maksimum hitboxa",
    ["lootvolumes.name.default"] = "Strefa łupu",
    ["lootvolumes.subtitle.locked"] = "Zamknięte",
    ["lootvolumes.subtitle.lootable"] = "Przeszukiwalne",
    ["lootvolumes.subtitle.noprofile"] = "Brak profilu łupu",
    ["lootvolumes.subtitle.searched"] = "Przeszukane",
    ["lootvolumes.use.forceopen"] = "Wymuś otwarcie",
    ["lootvolumes.use.search"] = "Przeszukaj",
    ["lootvolumes.validate.limit"] = "Hitbox strefy łupu może sięgać najwyżej do odległości {1} od swojego punktu początkowego.",
    ["lootvolumes.validate.order"] = "Minimum hitboxa strefy łupu musi pozostać mniejsze od maksimum.",
    ["lootvolumes.validate.scale"] = "Zmień rozmiar hitboxa strefy łupu zamiast go skalować.",
})
