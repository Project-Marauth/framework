if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["lootvolumes.editor.label"] = "Volume de saque",
    ["lootvolumes.field.profile"] = "Perfil de saque",
    ["lootvolumes.field.hitbox.min"] = "Hitbox mínima",
    ["lootvolumes.field.hitbox.max"] = "Hitbox máxima",
    ["lootvolumes.name.default"] = "Volume de saque",
    ["lootvolumes.subtitle.locked"] = "Trancado",
    ["lootvolumes.subtitle.lootable"] = "Saqueável",
    ["lootvolumes.subtitle.noprofile"] = "Sem perfil de saque",
    ["lootvolumes.subtitle.searched"] = "Revistado",
    ["lootvolumes.use.forceopen"] = "Forçar abertura",
    ["lootvolumes.use.search"] = "Vasculhar",
    ["lootvolumes.validate.limit"] = "A hitbox de um volume de saque pode alcançar no máximo {1} unidades a partir da origem.",
    ["lootvolumes.validate.order"] = "O mínimo da hitbox de um volume de saque deve ficar abaixo do máximo.",
    ["lootvolumes.validate.scale"] = "Redimensione a hitbox de um volume de saque em vez de escalá-la.",
})
