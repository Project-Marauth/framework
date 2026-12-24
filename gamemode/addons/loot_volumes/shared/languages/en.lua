if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["lootvolumes.editor.label"] = "Loot volume",
    ["lootvolumes.field.profile"] = "Loot profile",
    ["lootvolumes.field.hitbox.min"] = "Hitbox minimum",
    ["lootvolumes.field.hitbox.max"] = "Hitbox maximum",
    ["lootvolumes.name.default"] = "Loot Volume",
    ["lootvolumes.subtitle.locked"] = "Locked",
    ["lootvolumes.subtitle.lootable"] = "Lootable",
    ["lootvolumes.subtitle.noprofile"] = "No loot profile",
    ["lootvolumes.subtitle.searched"] = "Searched",
    ["lootvolumes.use.forceopen"] = "Force Open",
    ["lootvolumes.use.search"] = "Search",
    ["lootvolumes.validate.limit"] = "A loot volume's hitbox may reach at most {1} units from its origin.",
    ["lootvolumes.validate.order"] = "A loot volume's hitbox minimum must stay below its maximum.",
    ["lootvolumes.validate.scale"] = "Resize a loot volume's hitbox instead of scaling it.",
})
