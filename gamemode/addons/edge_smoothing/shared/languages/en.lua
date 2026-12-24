if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["edges.category.interface"] = "Interface",
    ["edges.option.enabled"] = "Smooth Hard Corners",
    ["edges.option.enabled.description"] = "Shades sharp corners of buildings as if they were slightly rounded. Needs GShader and costs a lot of performance on slower computers.",
    ["edges.option.radius"] = "Corner Roundness",
    ["edges.option.radius.description"] = "How wide the rounded part of a corner is, in units.",
    ["edges.option.strength"] = "Corner Smoothing Strength",
    ["edges.option.highlight"] = "Corner Highlight",
    ["edges.option.highlight.description"] = "How much light a rounded corner catches.",
    ["edges.performance"] = "the smoothing of hard corners",
})
