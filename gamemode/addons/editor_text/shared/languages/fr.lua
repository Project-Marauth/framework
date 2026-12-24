if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["editortext.command.description"] = "Affiche ou masque les notes laissées par les mappeurs sur la carte.",
    ["editortext.command.name"] = "Étiquettes de la carte",
    ["editortext.hidden"] = "Étiquettes de la carte masquées.",
    ["editortext.none"] = "Cette carte n'a aucune étiquette.",
    ["editortext.option.distance"] = "Distance des étiquettes de la carte",
    ["editortext.privilege.description"] = "Voir les notes laissées par les mappeurs sur la carte.",
    ["editortext.privilege.name"] = "Voir les étiquettes de la carte",
    ["editortext.shown"] = "Étiquettes de la carte affichées.",
})
