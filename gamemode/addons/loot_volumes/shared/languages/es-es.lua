if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["lootvolumes.editor.label"] = "Volumen de botín",
    ["lootvolumes.field.profile"] = "Perfil de botín",
    ["lootvolumes.field.hitbox.min"] = "Mínimo de la caja de colisión",
    ["lootvolumes.field.hitbox.max"] = "Máximo de la caja de colisión",
    ["lootvolumes.name.default"] = "Volumen de botín",
    ["lootvolumes.subtitle.locked"] = "Bloqueado",
    ["lootvolumes.subtitle.lootable"] = "Saqueable",
    ["lootvolumes.subtitle.noprofile"] = "Sin perfil de botín",
    ["lootvolumes.subtitle.searched"] = "Registrado",
    ["lootvolumes.use.forceopen"] = "Forzar apertura",
    ["lootvolumes.use.search"] = "Registrar",
    ["lootvolumes.validate.limit"] = "La caja de colisión de un volumen de botín puede alejarse como máximo {1} unidades de su origen.",
    ["lootvolumes.validate.order"] = "El mínimo de la caja de colisión de un volumen de botín debe quedar por debajo de su máximo.",
    ["lootvolumes.validate.scale"] = "Redimensiona la caja de colisión de un volumen de botín en lugar de escalarla.",
})
