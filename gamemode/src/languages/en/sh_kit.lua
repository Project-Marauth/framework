if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["kit.back"] = "Back",
    ["kit.cancel"] = "Cancel",
    ["kit.close"] = "Close",
    ["kit.menu"] = "Menu",
    ["kit.message"] = "Message",
    ["kit.search"] = "Search",
    ["kit.key.none"] = "None",
    ["kit.key.listening"] = "Press a key",
    ["kit.empty.title"] = "Nothing here",
    ["kit.empty.body"] = "There is nothing in this tab available to you.",
    ["kit.split.empty.title"] = "Nothing selected",
    ["kit.split.empty.body"] = "Pick an entry from the list to see it here.",
    ["kit.age.now"] = "just now",
    ["kit.age.minutes"] = "{1}m ago",
    ["kit.age.hours"] = "{1}h ago",
    ["kit.age.days"] = "{1}d ago",
})
