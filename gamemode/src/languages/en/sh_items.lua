if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["items.base.ammo.name"] = "Ammunition",
    ["items.base.ammo.description"] = "A box of ammunition.",
    ["items.base.food.name"] = "Food",
    ["items.base.food.description"] = "Something to eat.",
    ["items.base.medical.name"] = "Medical Supply",
    ["items.base.medical.description"] = "Field medicine.",
    ["items.action.loading"] = "Loading...",
    ["items.action.consuming"] = "Consuming...",
    ["items.action.treating"] = "Treating...",
})
