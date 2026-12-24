if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["frisk.action.search.label"] = "Durchsuchen",
    ["frisk.action.search.description"] = "Durchsuche, was sie bei sich tragen",
    ["frisk.error.search"] = "Beim Durchsuchen ist etwas schiefgegangen.",
    ["frisk.interaction.searching"] = "Durchsucht...",
    ["frisk.notice.searched"] = "Jemand durchsucht dich.",
    ["frisk.refuse.default"] = "Du kannst sie nicht durchsuchen.",
    ["frisk.refuse.deposit"] = "Du kannst nichts bei ihnen ablegen.",
    ["frisk.refuse.far"] = "Du bist zu weit entfernt.",
    ["frisk.refuse.issued"] = "Ausgegebene Ausrüstung kann nicht genommen werden.",
    ["frisk.refuse.notrestrained"] = "Sie sind nicht gefesselt.",
    ["frisk.refuse.now"] = "Das kannst du gerade nicht tun.",
    ["frisk.refuse.restrained"] = "Das kannst du nicht tun, solange du gefesselt bist.",
    ["frisk.refuse.take"] = "Das kann ihnen nicht abgenommen werden.",
    ["frisk.storage.name"] = "Habseligkeiten",
    ["frisk.storage.title"] = "HABSELIGKEITEN",
    ["frisk.subject.label"] = "Durchsuchung",
    ["frisk.subject.note"] = "Diese Gegenstände sind noch bei ihnen, nicht bei dir. Zieh einen in dein Inventar, um ihn an dich zu nehmen.",
    ["frisk.subject.unknown"] = "Unbekannt",
    ["frisk.uncuff.default"] = "Du kannst ihnen die Handschellen nicht abnehmen.",
    ["frisk.uncuff.notcuffed"] = "Sie tragen keine Handschellen.",
})
