if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["hooks.use.door.open"] = "Відчинити двері",
    ["hooks.use.door.locked"] = "Відчинити двері (замкнено)",
    ["hooks.nameplate.unknown"] = "Невідомо",
    ["hooks.marker.framework"] = "ФРЕЙМВОРК {1}",
    ["hooks.marker.versions"] = "ФРЕЙМВОРК {1}   СХЕМА {2}",
})
