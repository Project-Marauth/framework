if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["items.base.ammo.name"] = "Боеприпасы",
    ["items.base.ammo.description"] = "Коробка с боеприпасами.",
    ["items.base.food.name"] = "Еда",
    ["items.base.food.description"] = "Что-нибудь поесть.",
    ["items.base.medical.name"] = "Медицинский припас",
    ["items.base.medical.description"] = "Полевая медицина.",
    ["items.action.loading"] = "Загрузка...",
    ["items.action.consuming"] = "Употребление...",
    ["items.action.treating"] = "Лечение...",
})
