if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["time.never"] = "hiçbir zaman",
    ["time.short.minutes"] = "{1} dk",
    ["time.short.hours_minutes"] = "{1} sa {2} dk",
    ["time.short.days_hours"] = "{1} g {2} sa",
})
