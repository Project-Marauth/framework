if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["items.base.ammo.name"] = "Munitions",
    ["items.base.ammo.description"] = "Une boîte de munitions.",
    ["items.base.food.name"] = "Nourriture",
    ["items.base.food.description"] = "Quelque chose à manger.",
    ["items.base.medical.name"] = "Fourniture médicale",
    ["items.base.medical.description"] = "Médicaments de terrain.",
    ["items.action.loading"] = "Chargement...",
    ["items.action.consuming"] = "Consommation...",
    ["items.action.treating"] = "Soins...",
})
