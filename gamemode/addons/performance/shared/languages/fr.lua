if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["performance.category.interface"] = "Interface",
    ["performance.option.offer"] = "Proposer le mode performance",
    ["performance.option.offer.description"] = "Proposer des réglages plus légers lorsque le jeu tourne durablement au ralenti.",
    ["performance.list.and"] = "{1} et {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Fréquence d'images faible",
    ["performance.offer.body"] = "Votre jeu tourne à environ {1} images par seconde. Le mode performance réduit ce qui pèse le plus sur les ordinateurs lents : {2}. Vous pourrez modifier chacun de ces réglages plus tard dans Paramètres du menu F1.",
    ["performance.offer.keep"] = "Garder mes réglages",
    ["performance.offer.accept"] = "Activer le mode performance",
    ["performance.notice.later"] = "Le mode performance peut être activé plus tard dans Paramètres du menu F1.",
    ["performance.notice.on"] = "Le mode performance est activé. Modifiez ces réglages dans Paramètres du menu F1.",
})
