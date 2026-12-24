if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["items.base.ammo.name"] = "Munición",
    ["items.base.ammo.description"] = "Una caja de munición.",
    ["items.base.food.name"] = "Comida",
    ["items.base.food.description"] = "Algo para comer.",
    ["items.base.medical.name"] = "Suministro médico",
    ["items.base.medical.description"] = "Medicina de campo.",
    ["items.action.loading"] = "Cargando...",
    ["items.action.consuming"] = "Consumiendo...",
    ["items.action.treating"] = "Tratando...",
})
