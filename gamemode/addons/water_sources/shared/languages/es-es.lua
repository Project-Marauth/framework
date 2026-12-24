if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["watersources.editor.label"] = "Fuente de agua",
    ["watersources.field.clean"] = "Agua limpia",
    ["watersources.field.hitbox.min"] = "Hitbox mínimo",
    ["watersources.field.hitbox.max"] = "Hitbox máximo",
    ["watersources.interaction.drinking"] = "Bebiendo...",
    ["watersources.interaction.filling"] = "Llenando...",
    ["watersources.refuse.busy"] = "Estás ocupado.",
    ["watersources.refuse.fill"] = "No puedes llenar eso.",
    ["watersources.refuse.none"] = "No hay agua allí.",
    ["watersources.refuse.nothing"] = "No tienes nada que llenar.",
    ["watersources.refuse.now"] = "No puedes hacer eso ahora mismo.",
    ["watersources.refuse.room"] = "No tienes espacio para el recipiente lleno.",
    ["watersources.use.drink"] = "Beber",
    ["watersources.use.drinkdirty"] = "Beber agua sucia",
    ["watersources.use.fill"] = "Llenar recipiente",
    ["watersources.validate.limit"] = "El hitbox de una fuente de agua puede alejarse como máximo {1} unidades de su origen.",
    ["watersources.validate.order"] = "El hitbox mínimo de una fuente de agua debe seguir siendo menor que su máximo.",
    ["watersources.validate.scale"] = "Cambia el tamaño del hitbox de una fuente de agua en lugar de escalarlo.",
})
