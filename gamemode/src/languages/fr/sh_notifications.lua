if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["notifications.type.notice"] = "Avis",
    ["notifications.type.info"] = "Info",
    ["notifications.type.warning"] = "Avertissement",
    ["notifications.type.tip"] = "Astuce",
    ["notifications.type.success"] = "Succès",
    ["notifications.type.alert"] = "Alerte",
    ["notifications.type.error"] = "Erreur",
    ["notifications.type.admin"] = "Admin",
    ["notifications.type.push"] = "Push",
})
