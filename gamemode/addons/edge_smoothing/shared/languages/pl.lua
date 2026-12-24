if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["edges.category.interface"] = "Interfejs",
    ["edges.option.enabled"] = "Wygładzanie ostrych krawędzi",
    ["edges.option.enabled.description"] = "Cieniuje ostre krawędzie budynków tak, jakby były lekko zaokrąglone. Wymaga GShader i mocno obciąża wolniejsze komputery.",
    ["edges.option.radius"] = "Zaokrąglenie krawędzi",
    ["edges.option.radius.description"] = "Szerokość zaokrąglonej części krawędzi w jednostkach.",
    ["edges.option.strength"] = "Siła wygładzania krawędzi",
    ["edges.option.highlight"] = "Połysk krawędzi",
    ["edges.option.highlight.description"] = "Ile światła łapie zaokrąglona krawędź.",
    ["edges.performance"] = "wygładzanie ostrych krawędzi",
})
