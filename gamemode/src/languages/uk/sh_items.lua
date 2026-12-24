if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["items.base.ammo.name"] = "Боєприпаси",
    ["items.base.ammo.description"] = "Коробка з боєприпасами.",
    ["items.base.food.name"] = "Їжа",
    ["items.base.food.description"] = "Щось, що можна з'їсти.",
    ["items.base.medical.name"] = "Медичний припас",
    ["items.base.medical.description"] = "Польові ліки.",
    ["items.action.loading"] = "Завантаження...",
    ["items.action.consuming"] = "Споживання...",
    ["items.action.treating"] = "Лікування...",
})
