if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["debug.category"] = "Debug",
    ["debug.option.toolDescription"] = "Mostra questa sezione di debug quando il suo strumento o la sua funzione è attivo.",
    ["debug.option.developerDescription"] = "Mostra questa sezione di debug mentre la modalità sviluppatore è attiva (developer 1).",
})
