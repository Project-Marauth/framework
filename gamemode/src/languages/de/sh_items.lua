if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["items.base.ammo.name"] = "Munition",
    ["items.base.ammo.description"] = "Eine Schachtel Munition.",
    ["items.base.food.name"] = "Essen",
    ["items.base.food.description"] = "Etwas zum Essen.",
    ["items.base.medical.name"] = "Medizinischer Vorrat",
    ["items.base.medical.description"] = "Feldmedizin.",
    ["items.action.loading"] = "Lädt...",
    ["items.action.consuming"] = "Wird verzehrt...",
    ["items.action.treating"] = "Wird behandelt...",
})
