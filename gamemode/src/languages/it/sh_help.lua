if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["help.tab.title"] = "Aiuto",
    ["help.tab.description"] = "Contatta lo staff tramite i ticket di supporto e sfoglia le guide del server, le linee vocali e i titoli di coda.",
    ["help.empty.title"] = "Nessuna pagina di aiuto",
    ["help.empty.body"] = "Le pagine compaiono qui quando il framework o lo schema le registrano.",
})
