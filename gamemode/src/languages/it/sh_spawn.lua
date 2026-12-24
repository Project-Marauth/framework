if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["spawn.title"] = "Seleziona punto di spawn",
    ["spawn.zone.count.one"] = "{1} posizione",
    ["spawn.zone.count.other"] = "{1} posizioni",
    ["spawn.noZones.faction"] = "La tua fazione non ha zone di spawn su {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Non hai il permesso di eseguire questo comando.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] giocatore bersaglio non trovato.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} non ha zone di spawn su {2}.",
    ["spawn.refuse.expired"] = "La tua scelta di spawn è scaduta.",
    ["spawn.refuse.noLongerCurrent"] = "Quella scelta di spawn non è più valida.",
    ["spawn.refuse.malformed"] = "Scelta di spawn non valida.",
    ["spawn.refuse.notPlaying"] = "Non stai giocando con un personaggio.",
    ["spawn.refuse.notAvailable"] = "Quel punto di spawn non è disponibile per te.",
    ["spawn.refuse.unresolved"] = "Impossibile determinare quel punto di spawn.",
    ["spawn.chosen"] = "È stato scelto un punto di spawn per te.",
})
