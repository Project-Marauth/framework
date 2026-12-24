if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["spawn.title"] = "Select Spawnpoint",
    ["spawn.zone.count.one"] = "{1} Position",
    ["spawn.zone.count.other"] = "{1} Positions",
    ["spawn.noZones.faction"] = "Your faction has no spawn zones on {1}.",
    ["spawn.command.noPermission"] = "[marauth.spawn] You do not have permission to run this command.",
    ["spawn.command.targetMissing"] = "[marauth.spawn] target player not found.",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} has no spawn zones on {2}.",
    ["spawn.refuse.expired"] = "Your spawn selection has expired.",
    ["spawn.refuse.noLongerCurrent"] = "That spawn selection is no longer current.",
    ["spawn.refuse.malformed"] = "Malformed spawn selection.",
    ["spawn.refuse.notPlaying"] = "You are not playing a character.",
    ["spawn.refuse.notAvailable"] = "That spawn point is not available to you.",
    ["spawn.refuse.unresolved"] = "That spawn point could not be resolved.",
    ["spawn.chosen"] = "A spawn point was chosen for you.",
})
