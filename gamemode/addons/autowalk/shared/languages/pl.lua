if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["autowalk.category.gameplay"] = "Rozgrywka",
    ["autowalk.option.enabled"] = "Automatyczny chód podczas pisania",
    ["autowalk.option.keep"] = "Automatyczny chód trwa po czacie",
    ["autowalk.option.modifiers"] = "Automatyczny chód przytrzymuje sprint / kucanie",
    ["autowalk.option.anykey"] = "Automatyczny chód zatrzymuje się na każdym klawiszu",
})
