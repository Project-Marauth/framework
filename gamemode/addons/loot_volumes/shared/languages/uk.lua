if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["lootvolumes.editor.label"] = "Зона луту",
    ["lootvolumes.field.profile"] = "Профіль луту",
    ["lootvolumes.field.hitbox.min"] = "Мінімум хітбоксу",
    ["lootvolumes.field.hitbox.max"] = "Максимум хітбоксу",
    ["lootvolumes.name.default"] = "Зона луту",
    ["lootvolumes.subtitle.locked"] = "Заблоковано",
    ["lootvolumes.subtitle.lootable"] = "Можна обшукати",
    ["lootvolumes.subtitle.noprofile"] = "Немає профілю луту",
    ["lootvolumes.subtitle.searched"] = "Обшукано",
    ["lootvolumes.use.forceopen"] = "Примусово відкрити",
    ["lootvolumes.use.search"] = "Обшукати",
    ["lootvolumes.validate.limit"] = "Хітбокс зони луту може віддалятися від свого початку не більше ніж на {1} од.",
    ["lootvolumes.validate.order"] = "Мінімум хітбоксу зони луту має лишатися меншим за максимум.",
    ["lootvolumes.validate.scale"] = "Змінюйте розмір хітбоксу зони луту замість його масштабування.",
})
