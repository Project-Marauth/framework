if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["time.never"] = "nigdy",
    ["time.short.minutes"] = "{1} min",
    ["time.short.hours_minutes"] = "{1} godz. {2} min",
    ["time.short.days_hours"] = "{1} d {2} godz.",
})
