if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["items.base.ammo.name"] = "Munizioni",
    ["items.base.ammo.description"] = "Una scatola di munizioni.",
    ["items.base.food.name"] = "Cibo",
    ["items.base.food.description"] = "Qualcosa da mangiare.",
    ["items.base.medical.name"] = "Forniture mediche",
    ["items.base.medical.description"] = "Medicina da campo.",
    ["items.action.loading"] = "Caricamento...",
    ["items.action.consuming"] = "Consumando...",
    ["items.action.treating"] = "Curando...",
})
