if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["needs.hunger"] = "Hunger",
    ["needs.hunger.fine"] = "Gesättigt",
    ["needs.hunger.low"] = "Hungrig",
    ["needs.hunger.critical"] = "Ausgehungert",
    ["needs.hunger.empty"] = "Am Verhungern",
    ["needs.thirst"] = "Durst",
    ["needs.thirst.fine"] = "Gestillt",
    ["needs.thirst.low"] = "Durstig",
    ["needs.thirst.critical"] = "Ausgedörrt",
    ["needs.thirst.empty"] = "Dehydriert",
    ["needs.rest"] = "Erholung",
    ["needs.rest.fine"] = "Erholt",
    ["needs.rest.low"] = "Müde",
    ["needs.rest.critical"] = "Erschöpft",
    ["needs.rest.empty"] = "Schlafmangel",
})
