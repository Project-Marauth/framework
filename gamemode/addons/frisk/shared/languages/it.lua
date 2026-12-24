if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["frisk.action.search.label"] = "Perquisisci",
    ["frisk.action.search.description"] = "Controlla cosa sta portando questa persona",
    ["frisk.error.search"] = "Qualcosa è andato storto perquisendoli.",
    ["frisk.interaction.searching"] = "Perquisizione in corso...",
    ["frisk.notice.searched"] = "Qualcuno ti sta perquisendo.",
    ["frisk.refuse.default"] = "Non puoi perquisire questa persona.",
    ["frisk.refuse.deposit"] = "Non puoi lasciare nulla addosso a questa persona.",
    ["frisk.refuse.far"] = "Sei troppo distante.",
    ["frisk.refuse.issued"] = "L'equipaggiamento in dotazione non può essere preso.",
    ["frisk.refuse.notrestrained"] = "Questa persona non è immobilizzata.",
    ["frisk.refuse.now"] = "Non puoi farlo in questo momento.",
    ["frisk.refuse.restrained"] = "Non puoi farlo mentre sei immobilizzato.",
    ["frisk.refuse.take"] = "Questo non può essere preso da questa persona.",
    ["frisk.storage.name"] = "Effetti personali",
    ["frisk.storage.title"] = "EFFETTI PERSONALI",
    ["frisk.subject.label"] = "Perquisizione",
    ["frisk.subject.note"] = "Questi oggetti sono ancora addosso alla persona, non su di te. Trascinane uno nel tuo inventario per prenderlo.",
    ["frisk.subject.unknown"] = "Sconosciuto",
    ["frisk.uncuff.default"] = "Non puoi togliere le manette a questa persona.",
    ["frisk.uncuff.notcuffed"] = "Questa persona non è ammanettata.",
})
