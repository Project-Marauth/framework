if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["needs.hunger"] = "Głód",
    ["needs.hunger.fine"] = "Najedzony",
    ["needs.hunger.low"] = "Głodny",
    ["needs.hunger.critical"] = "Wygłodzony",
    ["needs.hunger.empty"] = "Umierający z głodu",
    ["needs.thirst"] = "Pragnienie",
    ["needs.thirst.fine"] = "Nawodniony",
    ["needs.thirst.low"] = "Spragniony",
    ["needs.thirst.critical"] = "Wysuszony",
    ["needs.thirst.empty"] = "Odwodniony",
    ["needs.rest"] = "Odpoczynek",
    ["needs.rest.fine"] = "Wypoczęty",
    ["needs.rest.low"] = "Zmęczony",
    ["needs.rest.critical"] = "Wyczerpany",
    ["needs.rest.empty"] = "Niedospany",
})
