if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["needs.hunger"] = "Faim",
    ["needs.hunger.fine"] = "Rassasié",
    ["needs.hunger.low"] = "Affamé",
    ["needs.hunger.critical"] = "Famélique",
    ["needs.hunger.empty"] = "Inanition",
    ["needs.thirst"] = "Soif",
    ["needs.thirst.fine"] = "Hydraté",
    ["needs.thirst.low"] = "Assoiffé",
    ["needs.thirst.critical"] = "Desséché",
    ["needs.thirst.empty"] = "Déshydraté",
    ["needs.rest"] = "Repos",
    ["needs.rest.fine"] = "Reposé",
    ["needs.rest.low"] = "Fatigué",
    ["needs.rest.critical"] = "Épuisé",
    ["needs.rest.empty"] = "Privé de sommeil",
})
