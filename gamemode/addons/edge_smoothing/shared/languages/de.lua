if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["edges.category.interface"] = "Interface",
    ["edges.option.enabled"] = "Harte Kanten glätten",
    ["edges.option.enabled.description"] = "Schattiert scharfe Gebäudekanten, als wären sie leicht abgerundet. Benötigt GShader und kostet auf langsameren Computern viel Leistung.",
    ["edges.option.radius"] = "Kantenrundung",
    ["edges.option.radius.description"] = "Wie breit der abgerundete Teil einer Kante ist, in Einheiten.",
    ["edges.option.strength"] = "Stärke der Kantenglättung",
    ["edges.option.highlight"] = "Kantenglanz",
    ["edges.option.highlight.description"] = "Wie viel Licht eine abgerundete Kante einfängt.",
    ["edges.performance"] = "das Glätten harter Kanten",
})
