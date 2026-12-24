if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["debug.category"] = "Debugowanie",
    ["debug.option.toolDescription"] = "Pokazuj tę sekcję debugowania, gdy jej narzędzie lub funkcja jest aktywna.",
    ["debug.option.developerDescription"] = "Pokazuj tę sekcję debugowania, gdy tryb dewelopera jest włączony (developer 1).",
})
