if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["items.base.ammo.name"] = "Amunicja",
    ["items.base.ammo.description"] = "Pudełko z amunicją.",
    ["items.base.food.name"] = "Jedzenie",
    ["items.base.food.description"] = "Coś do zjedzenia.",
    ["items.base.medical.name"] = "Materiał medyczny",
    ["items.base.medical.description"] = "Medycyna polowa.",
    ["items.action.loading"] = "Wczytywanie...",
    ["items.action.consuming"] = "Zużywanie...",
    ["items.action.treating"] = "Leczenie...",
})
