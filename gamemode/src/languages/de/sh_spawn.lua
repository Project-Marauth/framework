if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["spawn.title"] = "Spawnpunkt wählen",
    ["spawn.zone.count.one"] = "{1} Position",
    ["spawn.zone.count.other"] = "{1} Positionen",
    ["spawn.noZones.faction"] = "Deine Fraktion hat auf {1} keine Spawn-Zonen.",
    ["spawn.command.noPermission"] = "[marauth.spawn] Du hast keine Berechtigung, diesen Befehl auszuführen.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] Zielspieler nicht gefunden.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} hat auf {2} keine Spawn-Zonen.",
    ["spawn.refuse.expired"] = "Deine Spawn-Auswahl ist abgelaufen.",
    ["spawn.refuse.noLongerCurrent"] = "Diese Spawn-Auswahl ist nicht mehr aktuell.",
    ["spawn.refuse.malformed"] = "Fehlerhafte Spawn-Auswahl.",
    ["spawn.refuse.notPlaying"] = "Du spielst gerade keinen Charakter.",
    ["spawn.refuse.notAvailable"] = "Dieser Spawnpunkt steht dir nicht zur Verfügung.",
    ["spawn.refuse.unresolved"] = "Dieser Spawnpunkt konnte nicht aufgelöst werden.",
    ["spawn.chosen"] = "Ein Spawnpunkt wurde für dich gewählt.",
})
