if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["help.tab.title"] = "Aide",
    ["help.tab.description"] = "Contactez le staff via les tickets d'assistance, et parcourez les guides du serveur, les répliques vocales et les crédits.",
    ["help.empty.title"] = "Aucune page d'aide",
    ["help.empty.body"] = "Les pages apparaissent ici dès que le framework ou le schéma les enregistre.",
})
