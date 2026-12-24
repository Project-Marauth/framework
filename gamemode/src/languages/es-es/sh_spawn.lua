if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["spawn.title"] = "Elegir punto de aparición",
    ["spawn.zone.count.one"] = "{1} posición",
    ["spawn.zone.count.other"] = "{1} posiciones",
    ["spawn.noZones.faction"] = "Tu facción no tiene zonas de aparición en {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] No tienes permiso para ejecutar este comando.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] no se ha encontrado al jugador objetivo.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} no tiene zonas de aparición en {2}.",
    ["spawn.refuse.expired"] = "Tu selección de aparición ha caducado.",
    ["spawn.refuse.noLongerCurrent"] = "Esa selección de aparición ya no está vigente.",
    ["spawn.refuse.malformed"] = "Selección de aparición no válida.",
    ["spawn.refuse.notPlaying"] = "No estás jugando con ningún personaje.",
    ["spawn.refuse.notAvailable"] = "Ese punto de aparición no está disponible para ti.",
    ["spawn.refuse.unresolved"] = "No se ha podido resolver ese punto de aparición.",
    ["spawn.chosen"] = "Se ha elegido un punto de aparición por ti.",
})
