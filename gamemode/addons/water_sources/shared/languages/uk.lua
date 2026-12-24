if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["watersources.editor.label"] = "Джерело води",
    ["watersources.field.clean"] = "Чиста вода",
    ["watersources.field.hitbox.min"] = "Мінімум хітбоксу",
    ["watersources.field.hitbox.max"] = "Максимум хітбоксу",
    ["watersources.interaction.drinking"] = "Пиття...",
    ["watersources.interaction.filling"] = "Наповнення...",
    ["watersources.refuse.busy"] = "Ви зайняті.",
    ["watersources.refuse.fill"] = "Ви не можете цим наповнити.",
    ["watersources.refuse.none"] = "Тут немає води.",
    ["watersources.refuse.nothing"] = "Вам нічим наповнювати.",
    ["watersources.refuse.now"] = "Зараз ви не можете цього зробити.",
    ["watersources.refuse.room"] = "Немає місця для наповненої ємності.",
    ["watersources.use.drink"] = "Пити",
    ["watersources.use.drinkdirty"] = "Пити брудну воду",
    ["watersources.use.fill"] = "Наповнити ємність",
    ["watersources.validate.limit"] = "Хітбокс джерела води може віддалятися від свого початку не більш ніж на {1} одиниць.",
    ["watersources.validate.order"] = "Мінімум хітбоксу джерела води має лишатися меншим за максимум.",
    ["watersources.validate.scale"] = "Змінюйте розмір хітбоксу джерела води, а не масштабуйте його.",
})
