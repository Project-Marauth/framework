if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["time.never"] = "jamais",
    ["time.short.minutes"] = "{1} min",
    ["time.short.hours_minutes"] = "{1} h {2} min",
    ["time.short.days_hours"] = "{1} j {2} h",
})
