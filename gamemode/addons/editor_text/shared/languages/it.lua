if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["editortext.command.description"] = "Mostra o nasconde le note lasciate dai mapper nella mappa.",
    ["editortext.command.name"] = "Etichette della mappa",
    ["editortext.hidden"] = "Etichette della mappa nascoste.",
    ["editortext.none"] = "Questa mappa non ha etichette.",
    ["editortext.option.distance"] = "Distanza delle etichette della mappa",
    ["editortext.privilege.description"] = "Vedere le note lasciate dai mapper nella mappa.",
    ["editortext.privilege.name"] = "Vedere le etichette della mappa",
    ["editortext.shown"] = "Etichette della mappa visibili.",
})
