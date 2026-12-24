if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["needs.hunger"] = "Hambre",
    ["needs.hunger.fine"] = "Saciado",
    ["needs.hunger.low"] = "Hambriento",
    ["needs.hunger.critical"] = "Famélico",
    ["needs.hunger.empty"] = "Inanición",
    ["needs.thirst"] = "Sed",
    ["needs.thirst.fine"] = "Hidratado",
    ["needs.thirst.low"] = "Sediento",
    ["needs.thirst.critical"] = "Reseco",
    ["needs.thirst.empty"] = "Deshidratado",
    ["needs.rest"] = "Descanso",
    ["needs.rest.fine"] = "Descansado",
    ["needs.rest.low"] = "Cansado",
    ["needs.rest.critical"] = "Agotado",
    ["needs.rest.empty"] = "Privado de sueño",
})
