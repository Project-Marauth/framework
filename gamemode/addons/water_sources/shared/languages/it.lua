if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["watersources.editor.label"] = "Fonte d'acqua",
    ["watersources.field.clean"] = "Acqua pulita",
    ["watersources.field.hitbox.min"] = "Hitbox minimo",
    ["watersources.field.hitbox.max"] = "Hitbox massimo",
    ["watersources.interaction.drinking"] = "Bevendo...",
    ["watersources.interaction.filling"] = "Riempiendo...",
    ["watersources.refuse.busy"] = "Stai già facendo qualcos'altro.",
    ["watersources.refuse.fill"] = "Non è possibile riempire quello.",
    ["watersources.refuse.none"] = "Lì non c'è acqua.",
    ["watersources.refuse.nothing"] = "Non hai nulla da riempire.",
    ["watersources.refuse.now"] = "Non puoi farlo adesso.",
    ["watersources.refuse.room"] = "Non hai spazio per il contenitore pieno.",
    ["watersources.use.drink"] = "Bevi",
    ["watersources.use.drinkdirty"] = "Bevi acqua sporca",
    ["watersources.use.fill"] = "Riempi contenitore",
    ["watersources.validate.limit"] = "L'hitbox di una fonte d'acqua può estendersi al massimo di {1} unità dalla sua origine.",
    ["watersources.validate.order"] = "Il minimo dell'hitbox di una fonte d'acqua deve restare sotto il massimo.",
    ["watersources.validate.scale"] = "Ridimensiona l'hitbox di una fonte d'acqua invece di scalarla.",
})
