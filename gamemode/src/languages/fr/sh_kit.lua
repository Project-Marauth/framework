if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["kit.back"] = "Retour",
    ["kit.cancel"] = "Annuler",
    ["kit.close"] = "Fermer",
    ["kit.menu"] = "Menu",
    ["kit.message"] = "Message",
    ["kit.search"] = "Rechercher",
    ["kit.key.none"] = "Aucune",
    ["kit.key.listening"] = "Appuyez sur une touche",
    ["kit.empty.title"] = "Rien ici",
    ["kit.empty.body"] = "Il n'y a rien d'accessible pour vous dans cet onglet.",
    ["kit.split.empty.title"] = "Aucune sélection",
    ["kit.split.empty.body"] = "Choisissez une entrée dans la liste pour la voir ici.",
    ["kit.age.now"] = "à l'instant",
    ["kit.age.minutes"] = "il y a {1} min",
    ["kit.age.hours"] = "il y a {1} h",
    ["kit.age.days"] = "il y a {1} j",
})
