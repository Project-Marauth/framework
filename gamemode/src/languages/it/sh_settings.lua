if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["settings.title"] = "Impostazioni",
    ["settings.description"] = "Regola i comandi, l'audio e le preferenze dell'interfaccia.",
    ["settings.hint.keybind"] = "Clicca, poi premi un tasto, un pulsante del mouse o gira la rotella per assegnarlo. Il clic destro ripristina il valore predefinito.",
    ["settings.hint.listening"] = "Premi un tasto, un pulsante del mouse o gira la rotella per assegnarlo. Esc o un clic altrove annulla.",
    ["settings.hint.slider"] = "Trascina per regolare. Clicca il numero per digitare un valore esatto.",
    ["settings.hint.search"] = "Trova i nomi delle impostazioni, le categorie e le descrizioni; ogni parola deve comparire. Esc cancella la ricerca.",
    ["settings.count.one"] = "{1} impostazione",
    ["settings.count.other"] = "{1} impostazioni",
    ["settings.search"] = "Cerca",
    ["settings.search.placeholder"] = "Cerca impostazioni",
    ["settings.search.clear"] = "Cancella",
    ["settings.search.clear.tip"] = "Cancella ricerca",
    ["settings.search.results"] = "Risultati",
    ["settings.search.showing"] = "Mostrando {1} di {2}.",
    ["settings.search.empty.title"] = "Nessuna impostazione corrispondente",
    ["settings.search.empty.body"] = "Nessun risultato per quella ricerca. Prova un'altra parola o cancella la ricerca.",
    ["settings.empty.title"] = "Nessuna impostazione",
    ["settings.empty.body"] = "Non c'è ancora nulla da modificare qui. Le impostazioni compaiono quando il framework o il server ne aggiungono.",
})
