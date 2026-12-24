if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["performance.category.interface"] = "Interfaccia",
    ["performance.option.offer"] = "Proponi la modalità prestazioni",
    ["performance.option.offer.description"] = "Suggerisci impostazioni più leggere quando il gioco resta lento.",
    ["performance.list.and"] = "{1} e {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Frame rate basso",
    ["performance.offer.body"] = "Il tuo gioco gira a circa {1} fotogrammi al secondo. La modalità prestazioni abbassa ciò che pesa di più sui computer più lenti: {2}. Puoi cambiare ognuna di queste impostazioni più tardi nelle Impostazioni del menu F1.",
    ["performance.offer.keep"] = "Mantieni le mie impostazioni",
    ["performance.offer.accept"] = "Usa la modalità prestazioni",
    ["performance.notice.later"] = "La modalità prestazioni può essere attivata più tardi nelle Impostazioni del menu F1.",
    ["performance.notice.on"] = "La modalità prestazioni è attiva. Cambia ognuna di queste impostazioni nelle Impostazioni del menu F1.",
})
