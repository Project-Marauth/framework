if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["frisk.action.search.label"] = "Search",
    ["frisk.action.search.description"] = "Go through what they are carrying",
    ["frisk.error.search"] = "Something went wrong searching them.",
    ["frisk.interaction.searching"] = "Searching...",
    ["frisk.notice.searched"] = "Someone is searching you.",
    ["frisk.refuse.default"] = "You can't search them.",
    ["frisk.refuse.deposit"] = "You can't put anything on them.",
    ["frisk.refuse.far"] = "You are too far away.",
    ["frisk.refuse.issued"] = "Issued equipment can't be taken.",
    ["frisk.refuse.notrestrained"] = "They aren't restrained.",
    ["frisk.refuse.now"] = "You can't do that right now.",
    ["frisk.refuse.restrained"] = "You can't do that while restrained.",
    ["frisk.refuse.take"] = "That can't be taken from them.",
    ["frisk.storage.name"] = "Belongings",
    ["frisk.storage.title"] = "BELONGINGS",
    ["frisk.subject.label"] = "Frisking",
    ["frisk.subject.note"] = "These items are still on them, not on you. Drag one into your inventory to take it.",
    ["frisk.subject.unknown"] = "Unknown",
    ["frisk.uncuff.default"] = "You can't uncuff them.",
    ["frisk.uncuff.notcuffed"] = "They aren't handcuffed.",
})
