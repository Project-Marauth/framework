if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["hooks.use.door.open"] = "Открыть дверь",
    ["hooks.use.door.locked"] = "Открыть дверь (заперта)",
    ["hooks.nameplate.unknown"] = "Неизвестно",
    ["hooks.marker.framework"] = "ФРЕЙМВОРК {1}",
    ["hooks.marker.versions"] = "ФРЕЙМВОРК {1}   СХЕМА {2}",
})
