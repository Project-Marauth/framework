if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["spawn.title"] = "Choisir le point d'apparition",
    ["spawn.zone.count.one"] = "{1} position",
    ["spawn.zone.count.other"] = "{1} positions",
    ["spawn.noZones.faction"] = "Votre faction n'a aucune zone d'apparition sur {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Vous n'avez pas la permission d'exécuter cette commande.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] joueur cible introuvable.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} n'a aucune zone d'apparition sur {2}.",
    ["spawn.refuse.expired"] = "Votre choix de point d'apparition a expiré.",
    ["spawn.refuse.noLongerCurrent"] = "Ce choix de point d'apparition n'est plus valide.",
    ["spawn.refuse.malformed"] = "Choix de point d'apparition mal formé.",
    ["spawn.refuse.notPlaying"] = "Vous n'incarnez aucun personnage.",
    ["spawn.refuse.notAvailable"] = "Ce point d'apparition ne vous est pas accessible.",
    ["spawn.refuse.unresolved"] = "Ce point d'apparition n'a pas pu être déterminé.",
    ["spawn.chosen"] = "Un point d'apparition a été choisi pour vous.",
})
