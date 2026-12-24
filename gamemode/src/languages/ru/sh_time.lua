if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["time.never"] = "никогда",
    ["time.short.minutes"] = "{1} м",
    ["time.short.hours_minutes"] = "{1} ч {2} м",
    ["time.short.days_hours"] = "{1} д {2} ч",
})
