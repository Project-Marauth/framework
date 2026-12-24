if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["edges.category.interface"] = "Interface",
    ["edges.option.enabled"] = "Suavizar cantos vivos",
    ["edges.option.enabled.description"] = "Sombreia os cantos vivos dos prédios como se fossem levemente arredondados. Requer o GShader e pesa bastante em computadores mais lentos.",
    ["edges.option.radius"] = "Arredondamento dos cantos",
    ["edges.option.radius.description"] = "Largura da parte arredondada de um canto, em unidades.",
    ["edges.option.strength"] = "Intensidade da suavização dos cantos",
    ["edges.option.highlight"] = "Brilho dos cantos",
    ["edges.option.highlight.description"] = "Quanta luz um canto arredondado capta.",
    ["edges.performance"] = "a suavização dos cantos vivos",
})
