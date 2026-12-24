if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["edges.category.interface"] = "Interfaccia",
    ["edges.option.enabled"] = "Ammorbidisci gli spigoli",
    ["edges.option.enabled.description"] = "Ombreggia gli spigoli vivi degli edifici come se fossero leggermente arrotondati. Richiede GShader e pesa molto sulle prestazioni dei computer lenti.",
    ["edges.option.radius"] = "Rotondità degli spigoli",
    ["edges.option.radius.description"] = "Larghezza della parte arrotondata di uno spigolo, in unità.",
    ["edges.option.strength"] = "Intensità dell'ammorbidimento degli spigoli",
    ["edges.option.highlight"] = "Riflesso degli spigoli",
    ["edges.option.highlight.description"] = "Quanta luce cattura uno spigolo arrotondato.",
    ["edges.performance"] = "l'ammorbidimento degli spigoli",
})
