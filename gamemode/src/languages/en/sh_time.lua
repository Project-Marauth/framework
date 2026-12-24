if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["time.never"] = "never",
    ["time.short.minutes"] = "{1}m",
    ["time.short.hours_minutes"] = "{1}h {2}m",
    ["time.short.days_hours"] = "{1}d {2}h",
})
