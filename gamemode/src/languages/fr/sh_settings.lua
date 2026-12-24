if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["settings.title"] = "Paramètres",
    ["settings.description"] = "Ajustez vos commandes, vos préférences audio et d'interface.",
    ["settings.hint.keybind"] = "Cliquez, puis appuyez sur une touche, un bouton de souris ou tournez la molette pour l'assigner. Le clic droit rétablit la valeur par défaut.",
    ["settings.hint.listening"] = "Appuyez sur une touche, un bouton de souris ou tournez la molette pour l'assigner. Échap ou un clic ailleurs annule.",
    ["settings.hint.slider"] = "Faites glisser pour ajuster. Cliquez sur le nombre pour saisir une valeur exacte.",
    ["settings.hint.search"] = "Correspond aux noms de paramètres, aux catégories et aux descriptions ; chaque mot doit apparaître. Échap efface la recherche.",
    ["settings.count.one"] = "{1} paramètre",
    ["settings.count.other"] = "{1} paramètres",
    ["settings.search"] = "Rechercher",
    ["settings.search.placeholder"] = "Rechercher des paramètres",
    ["settings.search.clear"] = "Effacer",
    ["settings.search.clear.tip"] = "Effacer la recherche",
    ["settings.search.results"] = "Résultats",
    ["settings.search.showing"] = "Affichage de {1} sur {2}.",
    ["settings.search.empty.title"] = "Aucun paramètre correspondant",
    ["settings.search.empty.body"] = "Rien ne correspond à cette recherche. Essayez un autre mot ou effacez la recherche.",
    ["settings.empty.title"] = "Aucun paramètre",
    ["settings.empty.body"] = "Il n'y a encore rien à modifier ici. Les paramètres apparaissent dès que le framework ou le serveur en ajoute.",
})
