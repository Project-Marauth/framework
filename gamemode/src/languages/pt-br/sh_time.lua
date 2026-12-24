if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["time.never"] = "nunca",
    ["time.short.minutes"] = "{1}min",
    ["time.short.hours_minutes"] = "{1}h {2}min",
    ["time.short.days_hours"] = "{1}d {2}h",
})
