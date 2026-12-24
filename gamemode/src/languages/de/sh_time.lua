if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["time.never"] = "nie",
    ["time.short.minutes"] = "{1} Min",
    ["time.short.hours_minutes"] = "{1} Std {2} Min",
    ["time.short.days_hours"] = "{1} T {2} Std",
})
