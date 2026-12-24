if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["lootvolumes.editor.label"] = "Volume de fouille",
    ["lootvolumes.field.profile"] = "Profil de butin",
    ["lootvolumes.field.hitbox.min"] = "Minimum de la hitbox",
    ["lootvolumes.field.hitbox.max"] = "Maximum de la hitbox",
    ["lootvolumes.name.default"] = "Volume de fouille",
    ["lootvolumes.subtitle.locked"] = "Verrouillé",
    ["lootvolumes.subtitle.lootable"] = "Fouillable",
    ["lootvolumes.subtitle.noprofile"] = "Aucun profil de butin",
    ["lootvolumes.subtitle.searched"] = "Fouillé",
    ["lootvolumes.use.forceopen"] = "Forcer l'ouverture",
    ["lootvolumes.use.search"] = "Fouiller",
    ["lootvolumes.validate.limit"] = "La hitbox d'un volume de fouille peut s'étendre à {1} unités au maximum de son origine.",
    ["lootvolumes.validate.order"] = "Le minimum de la hitbox d'un volume de fouille doit rester inférieur à son maximum.",
    ["lootvolumes.validate.scale"] = "Redimensionnez la hitbox d'un volume de fouille au lieu de la mettre à l'échelle.",
})
