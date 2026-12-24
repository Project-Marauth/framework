if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["lootvolumes.editor.label"] = "Volume di saccheggio",
    ["lootvolumes.field.profile"] = "Profilo di saccheggio",
    ["lootvolumes.field.hitbox.min"] = "Hitbox minimo",
    ["lootvolumes.field.hitbox.max"] = "Hitbox massimo",
    ["lootvolumes.name.default"] = "Volume di saccheggio",
    ["lootvolumes.subtitle.locked"] = "Chiuso a chiave",
    ["lootvolumes.subtitle.lootable"] = "Saccheggiabile",
    ["lootvolumes.subtitle.noprofile"] = "Nessun profilo di saccheggio",
    ["lootvolumes.subtitle.searched"] = "Perquisito",
    ["lootvolumes.use.forceopen"] = "Forza apertura",
    ["lootvolumes.use.search"] = "Perquisisci",
    ["lootvolumes.validate.limit"] = "L'hitbox di un volume di saccheggio può estendersi al massimo di {1} unità dalla sua origine.",
    ["lootvolumes.validate.order"] = "Il minimo dell'hitbox di un volume di saccheggio deve restare sotto il massimo.",
    ["lootvolumes.validate.scale"] = "Ridimensiona l'hitbox di un volume di saccheggio invece di scalarlo.",
})
