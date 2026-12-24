if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["help.tab.title"] = "Help",
    ["help.tab.description"] = "Reach staff through support tickets, and browse server guides, voice lines and credits.",
    ["help.empty.title"] = "No help pages",
    ["help.empty.body"] = "Pages appear here once the framework or the schema registers them.",
})
