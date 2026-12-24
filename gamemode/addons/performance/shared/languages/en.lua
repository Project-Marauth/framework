if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["performance.category.interface"] = "Interface",
    ["performance.option.offer"] = "Offer Performance Mode",
    ["performance.option.offer.description"] = "Suggest lighter settings when the game keeps running slowly.",
    ["performance.list.and"] = "{1} and {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Low frame rate",
    ["performance.offer.body"] = "Your game has been running at about {1} frames per second. Performance mode turns down what costs slower computers the most: {2}. You can change any of it later under Settings in the F1 menu.",
    ["performance.offer.keep"] = "Keep my settings",
    ["performance.offer.accept"] = "Use performance mode",
    ["performance.notice.later"] = "Performance mode can be switched on later under Settings in the F1 menu.",
    ["performance.notice.on"] = "Performance mode is on. Change any of it under Settings in the F1 menu.",
})
