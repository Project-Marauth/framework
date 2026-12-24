if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["autowalk.category.gameplay"] = "Gameplay",
    ["autowalk.option.enabled"] = "Auto Walk While Typing",
    ["autowalk.option.keep"] = "Auto Walk Continues After Chat",
    ["autowalk.option.modifiers"] = "Auto Walk Holds Sprint / Crouch",
    ["autowalk.option.anykey"] = "Auto Walk Stops On Any Key",
})
