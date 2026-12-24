if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["watersources.editor.label"] = "Fonte de água",
    ["watersources.field.clean"] = "Água potável",
    ["watersources.field.hitbox.min"] = "Mínimo da hitbox",
    ["watersources.field.hitbox.max"] = "Máximo da hitbox",
    ["watersources.interaction.drinking"] = "Bebendo...",
    ["watersources.interaction.filling"] = "Enchendo...",
    ["watersources.refuse.busy"] = "Você está ocupado.",
    ["watersources.refuse.fill"] = "Você não conseguiu encher isso.",
    ["watersources.refuse.none"] = "Não há água aí.",
    ["watersources.refuse.nothing"] = "Você não tem nada para encher.",
    ["watersources.refuse.now"] = "Você não pode fazer isso agora.",
    ["watersources.refuse.room"] = "Você não tem espaço para o recipiente cheio.",
    ["watersources.use.drink"] = "Beber",
    ["watersources.use.drinkdirty"] = "Beber água suja",
    ["watersources.use.fill"] = "Encher recipiente",
    ["watersources.validate.limit"] = "A hitbox de uma fonte de água pode alcançar no máximo {1} unidades a partir da origem.",
    ["watersources.validate.order"] = "O mínimo da hitbox de uma fonte de água deve ficar abaixo do máximo.",
    ["watersources.validate.scale"] = "Redimensione a hitbox de uma fonte de água em vez de escalá-la.",
})
