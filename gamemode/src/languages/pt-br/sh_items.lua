if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["items.base.ammo.name"] = "Munição",
    ["items.base.ammo.description"] = "Uma caixa de munição.",
    ["items.base.food.name"] = "Comida",
    ["items.base.food.description"] = "Algo para comer.",
    ["items.base.medical.name"] = "Suprimento médico",
    ["items.base.medical.description"] = "Medicina de campo.",
    ["items.action.loading"] = "Carregando...",
    ["items.action.consuming"] = "Consumindo...",
    ["items.action.treating"] = "Tratando...",
})
