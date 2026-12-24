if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["autowalk.category.gameplay"] = "Gameplay",
    ["autowalk.option.enabled"] = "Cammina automaticamente mentre scrivi",
    ["autowalk.option.keep"] = "Il cammino automatico continua dopo la chat",
    ["autowalk.option.modifiers"] = "Il cammino automatico mantiene sprint / accovacciamento",
    ["autowalk.option.anykey"] = "Il cammino automatico si ferma a qualsiasi tasto",
})
