if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["needs.hunger"] = "Fame",
    ["needs.hunger.fine"] = "Sazio",
    ["needs.hunger.low"] = "Affamato",
    ["needs.hunger.critical"] = "Denutrito",
    ["needs.hunger.empty"] = "Morente di fame",
    ["needs.thirst"] = "Sete",
    ["needs.thirst.fine"] = "Idratato",
    ["needs.thirst.low"] = "Assetato",
    ["needs.thirst.critical"] = "Riarso",
    ["needs.thirst.empty"] = "Disidratato",
    ["needs.rest"] = "Riposo",
    ["needs.rest.fine"] = "Riposato",
    ["needs.rest.low"] = "Stanco",
    ["needs.rest.critical"] = "Esausto",
    ["needs.rest.empty"] = "Privo di sonno",
})
