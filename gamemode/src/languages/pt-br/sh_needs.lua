if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["needs.hunger"] = "Fome",
    ["needs.hunger.fine"] = "Saciado",
    ["needs.hunger.low"] = "Com fome",
    ["needs.hunger.critical"] = "Faminto",
    ["needs.hunger.empty"] = "Morrendo de fome",
    ["needs.thirst"] = "Sede",
    ["needs.thirst.fine"] = "Hidratado",
    ["needs.thirst.low"] = "Com sede",
    ["needs.thirst.critical"] = "Ressecado",
    ["needs.thirst.empty"] = "Desidratado",
    ["needs.rest"] = "Descanso",
    ["needs.rest.fine"] = "Descansado",
    ["needs.rest.low"] = "Cansado",
    ["needs.rest.critical"] = "Exausto",
    ["needs.rest.empty"] = "Privado de sono",
})
