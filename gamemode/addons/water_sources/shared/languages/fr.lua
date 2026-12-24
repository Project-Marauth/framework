if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["watersources.editor.label"] = "Point d'eau",
    ["watersources.field.clean"] = "Eau potable",
    ["watersources.field.hitbox.min"] = "Hitbox minimale",
    ["watersources.field.hitbox.max"] = "Hitbox maximale",
    ["watersources.interaction.drinking"] = "Boire...",
    ["watersources.interaction.filling"] = "Remplissage...",
    ["watersources.refuse.busy"] = "Vous êtes occupé.",
    ["watersources.refuse.fill"] = "Vous ne pouvez pas remplir cela.",
    ["watersources.refuse.none"] = "Il n'y a pas d'eau ici.",
    ["watersources.refuse.nothing"] = "Vous n'avez rien à remplir.",
    ["watersources.refuse.now"] = "Vous ne pouvez pas faire cela pour le moment.",
    ["watersources.refuse.room"] = "Vous n'avez pas de place pour le contenant rempli.",
    ["watersources.use.drink"] = "Boire",
    ["watersources.use.drinkdirty"] = "Boire de l'eau sale",
    ["watersources.use.fill"] = "Remplir le contenant",
    ["watersources.validate.limit"] = "La hitbox d'un point d'eau ne peut pas s'étendre à plus de {1} unités de son origine.",
    ["watersources.validate.order"] = "La hitbox minimale d'un point d'eau doit rester inférieure à sa maximale.",
    ["watersources.validate.scale"] = "Redimensionnez la hitbox d'un point d'eau au lieu de la mettre à l'échelle.",
})
