if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["watersources.editor.label"] = "Water source",
    ["watersources.field.clean"] = "Clean water",
    ["watersources.field.hitbox.min"] = "Hitbox minimum",
    ["watersources.field.hitbox.max"] = "Hitbox maximum",
    ["watersources.interaction.drinking"] = "Drinking...",
    ["watersources.interaction.filling"] = "Filling...",
    ["watersources.refuse.busy"] = "You are busy.",
    ["watersources.refuse.fill"] = "You could not fill that.",
    ["watersources.refuse.none"] = "There is no water there.",
    ["watersources.refuse.nothing"] = "You have nothing to fill.",
    ["watersources.refuse.now"] = "You can't do that right now.",
    ["watersources.refuse.room"] = "You have no room for the filled container.",
    ["watersources.use.drink"] = "Drink",
    ["watersources.use.drinkdirty"] = "Drink dirty water",
    ["watersources.use.fill"] = "Fill container",
    ["watersources.validate.limit"] = "A water source's hitbox may reach at most {1} units from its origin.",
    ["watersources.validate.order"] = "A water source's hitbox minimum must stay below its maximum.",
    ["watersources.validate.scale"] = "Resize a water source's hitbox instead of scaling it.",
})
