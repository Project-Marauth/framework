if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["drag.action.release.label"] = "Lascia",
    ["drag.action.release.description"] = "Smetti di trascinare questa persona",
    ["drag.action.start.label"] = "Trascina",
    ["drag.action.start.description"] = "Afferrali e trascinali con te",
    ["drag.lost.grip"] = "Hai perso la presa su questa persona.",
    ["drag.lost.restraint"] = "Questa persona non è più immobilizzata.",
    ["drag.notice.held"] = "Qualcuno ti ha afferrato.",
    ["drag.notice.holding"] = "Premi ricarica per lasciare questa persona.",
    ["drag.refuse.busy"] = "Stai già trascinando qualcuno.",
    ["drag.refuse.default"] = "Non puoi trascinare questa persona.",
    ["drag.refuse.far"] = "Sei troppo distante.",
    ["drag.refuse.held"] = "Qualcun altro tiene già questa persona.",
    ["drag.refuse.movethem"] = "Non puoi spostarli in questo momento.",
    ["drag.refuse.notrestrained"] = "Questa persona non è immobilizzata.",
    ["drag.refuse.now"] = "Non puoi farlo in questo momento.",
    ["drag.refuse.restrained"] = "Non puoi farlo mentre sei immobilizzato.",
})
