if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["lootvolumes.editor.label"] = "Зона добычи",
    ["lootvolumes.field.profile"] = "Профиль добычи",
    ["lootvolumes.field.hitbox.min"] = "Минимум хитбокса",
    ["lootvolumes.field.hitbox.max"] = "Максимум хитбокса",
    ["lootvolumes.name.default"] = "Зона добычи",
    ["lootvolumes.subtitle.locked"] = "Заперто",
    ["lootvolumes.subtitle.lootable"] = "Обыскиваемо",
    ["lootvolumes.subtitle.noprofile"] = "Нет профиля добычи",
    ["lootvolumes.subtitle.searched"] = "Обыскано",
    ["lootvolumes.use.forceopen"] = "Взломать",
    ["lootvolumes.use.search"] = "Обыскать",
    ["lootvolumes.validate.limit"] = "Хитбокс зоны добычи может находиться не дальше {1} ед. от точки привязки.",
    ["lootvolumes.validate.order"] = "Минимум хитбокса зоны добычи должен быть меньше максимума.",
    ["lootvolumes.validate.scale"] = "Изменяйте размер хитбокса зоны добычи, а не её масштаб.",
})
