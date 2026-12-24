if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["frisk.action.search.label"] = "Registrar",
    ["frisk.action.search.description"] = "Revisa lo que lleva encima",
    ["frisk.error.search"] = "Algo salió mal al registrarlos.",
    ["frisk.interaction.searching"] = "Registrando...",
    ["frisk.notice.searched"] = "Alguien te está registrando.",
    ["frisk.refuse.default"] = "No puedes registrarlos.",
    ["frisk.refuse.deposit"] = "No puedes dejarles nada encima.",
    ["frisk.refuse.far"] = "Estás demasiado lejos.",
    ["frisk.refuse.issued"] = "El equipo asignado no se puede quitar.",
    ["frisk.refuse.notrestrained"] = "No están inmovilizados.",
    ["frisk.refuse.now"] = "No puedes hacer eso ahora mismo.",
    ["frisk.refuse.restrained"] = "No puedes hacer eso mientras estás inmovilizado.",
    ["frisk.refuse.take"] = "Eso no se les puede quitar.",
    ["frisk.storage.name"] = "Pertenencias",
    ["frisk.storage.title"] = "PERTENENCIAS",
    ["frisk.subject.label"] = "Registrando",
    ["frisk.subject.note"] = "Estos objetos siguen encima de esa persona, no en ti. Arrastra uno a tu inventario para tomarlo.",
    ["frisk.subject.unknown"] = "Desconocido",
    ["frisk.uncuff.default"] = "No puedes quitarles las esposas.",
    ["frisk.uncuff.notcuffed"] = "No están esposados.",
})
