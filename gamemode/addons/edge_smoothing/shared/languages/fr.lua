if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["edges.category.interface"] = "Interface",
    ["edges.option.enabled"] = "Adoucir les angles vifs",
    ["edges.option.enabled.description"] = "Ombre les angles vifs des bâtiments comme s'ils étaient légèrement arrondis. Nécessite GShader et coûte beaucoup de performances sur les ordinateurs lents.",
    ["edges.option.radius"] = "Arrondi des angles",
    ["edges.option.radius.description"] = "Largeur de la partie arrondie d'un angle, en unités.",
    ["edges.option.strength"] = "Intensité de l'adoucissement des angles",
    ["edges.option.highlight"] = "Reflet des angles",
    ["edges.option.highlight.description"] = "Quantité de lumière captée par un angle arrondi.",
    ["edges.performance"] = "l'adoucissement des angles vifs",
})
