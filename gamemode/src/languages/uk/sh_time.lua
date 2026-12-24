if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["time.never"] = "ніколи",
    ["time.short.minutes"] = "{1}хв",
    ["time.short.hours_minutes"] = "{1}г {2}хв",
    ["time.short.days_hours"] = "{1}д {2}г",
})
