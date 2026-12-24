if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["exhaustion.category.audio"] = "Audio",
    ["exhaustion.category.interface"] = "Interface",
    ["exhaustion.choice.eyeshape.one"] = "Un œil large",
    ["exhaustion.choice.eyeshape.two"] = "Deux yeux",
    ["exhaustion.choice.lidlook.black"] = "Noir uni",
    ["exhaustion.choice.lidlook.glow"] = "Lueur chaude et douce",
    ["exhaustion.choice.lidlook.vessels"] = "Lumière et vaisseaux sanguins",
    ["exhaustion.option.effects"] = "Effets d'écran de fatigue",
    ["exhaustion.option.eyeshape"] = "Forme des yeux (fatigue)",
    ["exhaustion.option.lidlook"] = "Apparence des paupières (fatigue)",
    ["exhaustion.option.music"] = "Volume de la musique (fatigue)",
    ["exhaustion.reason.passout"] = "Vous vous évanouissez d'épuisement.",
})
