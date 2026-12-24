if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["drag.action.release.label"] = "Lâcher",
    ["drag.action.release.description"] = "Arrêter de les traîner",
    ["drag.action.start.label"] = "Traîner",
    ["drag.action.start.description"] = "Saisissez-les et tirez-les avec vous",
    ["drag.lost.grip"] = "Vous les avez lâchés.",
    ["drag.lost.restraint"] = "Ils ne sont plus entravés.",
    ["drag.notice.held"] = "Quelqu'un vous tient.",
    ["drag.notice.holding"] = "Appuyez sur recharger pour les lâcher.",
    ["drag.refuse.busy"] = "Vous traînez déjà quelqu'un.",
    ["drag.refuse.default"] = "Vous ne pouvez pas les traîner.",
    ["drag.refuse.far"] = "Vous êtes trop loin.",
    ["drag.refuse.held"] = "Quelqu'un d'autre les tient déjà.",
    ["drag.refuse.movethem"] = "Vous ne pouvez pas les déplacer pour le moment.",
    ["drag.refuse.notrestrained"] = "Ils ne sont pas entravés.",
    ["drag.refuse.now"] = "Vous ne pouvez pas faire cela pour le moment.",
    ["drag.refuse.restrained"] = "Vous ne pouvez pas faire cela en étant entravé.",
})
