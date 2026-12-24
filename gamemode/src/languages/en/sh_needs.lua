if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["needs.hunger"] = "Hunger",
    ["needs.hunger.fine"] = "Sated",
    ["needs.hunger.low"] = "Hungry",
    ["needs.hunger.critical"] = "Famished",
    ["needs.hunger.empty"] = "Starving",
    ["needs.thirst"] = "Thirst",
    ["needs.thirst.fine"] = "Hydrated",
    ["needs.thirst.low"] = "Thirsty",
    ["needs.thirst.critical"] = "Parched",
    ["needs.thirst.empty"] = "Dehydrated",
    ["needs.rest"] = "Rest",
    ["needs.rest.fine"] = "Rested",
    ["needs.rest.low"] = "Tired",
    ["needs.rest.critical"] = "Exhausted",
    ["needs.rest.empty"] = "Sleep-deprived",
})
