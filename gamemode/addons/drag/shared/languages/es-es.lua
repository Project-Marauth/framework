if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["drag.action.release.label"] = "Soltar",
    ["drag.action.release.description"] = "Dejar de arrastrarlos",
    ["drag.action.start.label"] = "Arrastrar",
    ["drag.action.start.description"] = "Agárralos y arrástralos contigo",
    ["drag.lost.grip"] = "Has perdido el agarre sobre ellos.",
    ["drag.lost.restraint"] = "Ya no están inmovilizados.",
    ["drag.notice.held"] = "Alguien te ha agarrado.",
    ["drag.notice.holding"] = "Pulsa recargar para soltarlos.",
    ["drag.refuse.busy"] = "Ya estás arrastrando a alguien.",
    ["drag.refuse.default"] = "No puedes arrastrarlos.",
    ["drag.refuse.far"] = "Estás demasiado lejos.",
    ["drag.refuse.held"] = "Otra persona los tiene agarrados.",
    ["drag.refuse.movethem"] = "No puedes moverlos ahora mismo.",
    ["drag.refuse.notrestrained"] = "No están inmovilizados.",
    ["drag.refuse.now"] = "No puedes hacer eso ahora mismo.",
    ["drag.refuse.restrained"] = "No puedes hacer eso mientras estás inmovilizado.",
})
