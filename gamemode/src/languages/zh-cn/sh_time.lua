if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["time.never"] = "从不",
    ["time.short.minutes"] = "{1} 分",
    ["time.short.hours_minutes"] = "{1} 时 {2} 分",
    ["time.short.days_hours"] = "{1} 天 {2} 时",
})
