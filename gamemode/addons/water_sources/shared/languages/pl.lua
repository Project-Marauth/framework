if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["watersources.editor.label"] = "Źródło wody",
    ["watersources.field.clean"] = "Czysta woda",
    ["watersources.field.hitbox.min"] = "Minimum hitboksu",
    ["watersources.field.hitbox.max"] = "Maksimum hitboksu",
    ["watersources.interaction.drinking"] = "Picie...",
    ["watersources.interaction.filling"] = "Napełnianie...",
    ["watersources.refuse.busy"] = "Trwa inna czynność.",
    ["watersources.refuse.fill"] = "Nie udało się tego napełnić.",
    ["watersources.refuse.none"] = "Nie ma tu wody.",
    ["watersources.refuse.nothing"] = "Nie masz czego napełnić.",
    ["watersources.refuse.now"] = "Nie można tego teraz zrobić.",
    ["watersources.refuse.room"] = "Nie masz miejsca na napełniony pojemnik.",
    ["watersources.use.drink"] = "Pij",
    ["watersources.use.drinkdirty"] = "Pij brudną wodę",
    ["watersources.use.fill"] = "Napełnij pojemnik",
    ["watersources.validate.limit"] = "Hitbox źródła wody może sięgać maks. {1} jedn. od swojego punktu początkowego.",
    ["watersources.validate.order"] = "Minimum hitboksu źródła wody musi pozostać poniżej jego maksimum.",
    ["watersources.validate.scale"] = "Zmień rozmiar hitboksu źródła wody zamiast go skalować.",
})
