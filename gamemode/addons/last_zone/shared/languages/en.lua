if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["lastzone.category.spawning"] = "Spawning",
    ["lastzone.field.return"] = "Return here on rejoin",
    ["lastzone.option.label"] = "Last Location",
})
