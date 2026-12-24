if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["time.never"] = "mai",
    ["time.short.minutes"] = "{1}m",
    ["time.short.hours_minutes"] = "{1}h {2}m",
    ["time.short.days_hours"] = "{1}g {2}h",
})
