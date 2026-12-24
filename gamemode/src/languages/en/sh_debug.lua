if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["debug.category"] = "Debug",
    ["debug.option.toolDescription"] = "Show this debug section when its tool or feature is active.",
    ["debug.option.developerDescription"] = "Show this debug section while developer mode is enabled (developer 1).",
})
