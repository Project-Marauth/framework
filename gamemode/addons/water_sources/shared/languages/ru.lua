if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["watersources.editor.label"] = "Источник воды",
    ["watersources.field.clean"] = "Чистая вода",
    ["watersources.field.hitbox.min"] = "Минимум хитбокса",
    ["watersources.field.hitbox.max"] = "Максимум хитбокса",
    ["watersources.interaction.drinking"] = "Пьёт...",
    ["watersources.interaction.filling"] = "Наполняет...",
    ["watersources.refuse.busy"] = "Вы заняты.",
    ["watersources.refuse.fill"] = "Не удалось наполнить.",
    ["watersources.refuse.none"] = "Здесь нет воды.",
    ["watersources.refuse.nothing"] = "Нечего наполнять.",
    ["watersources.refuse.now"] = "Сейчас это нельзя сделать.",
    ["watersources.refuse.room"] = "Нет места для наполненной ёмкости.",
    ["watersources.use.drink"] = "Пить",
    ["watersources.use.drinkdirty"] = "Пить грязную воду",
    ["watersources.use.fill"] = "Наполнить ёмкость",
    ["watersources.validate.limit"] = "Хитбокс источника воды может отстоять от своей точки не более чем на {1} ед.",
    ["watersources.validate.order"] = "Минимум хитбокса источника воды должен оставаться ниже максимума.",
    ["watersources.validate.scale"] = "Меняйте размер хитбокса источника воды, а не его масштаб.",
})
