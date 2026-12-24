if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["lootvolumes.editor.label"] = "Plünderbereich",
    ["lootvolumes.field.profile"] = "Beuteprofil",
    ["lootvolumes.field.hitbox.min"] = "Hitbox-Minimum",
    ["lootvolumes.field.hitbox.max"] = "Hitbox-Maximum",
    ["lootvolumes.name.default"] = "Plünderbereich",
    ["lootvolumes.subtitle.locked"] = "Verschlossen",
    ["lootvolumes.subtitle.lootable"] = "Plünderbar",
    ["lootvolumes.subtitle.noprofile"] = "Kein Beuteprofil",
    ["lootvolumes.subtitle.searched"] = "Durchsucht",
    ["lootvolumes.use.forceopen"] = "Aufbrechen",
    ["lootvolumes.use.search"] = "Durchsuchen",
    ["lootvolumes.validate.limit"] = "Die Hitbox eines Plünderbereichs darf höchstens {1} Einheiten von ihrem Ursprung entfernt sein.",
    ["lootvolumes.validate.order"] = "Das Minimum der Hitbox eines Plünderbereichs muss unter seinem Maximum bleiben.",
    ["lootvolumes.validate.scale"] = "Passe die Hitbox eines Plünderbereichs an, statt sie zu skalieren.",
})
