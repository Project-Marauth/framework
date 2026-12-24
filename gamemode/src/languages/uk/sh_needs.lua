if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["needs.hunger"] = "Голод",
    ["needs.hunger.fine"] = "Ситий",
    ["needs.hunger.low"] = "Голодний",
    ["needs.hunger.critical"] = "Виснажений голодом",
    ["needs.hunger.empty"] = "Голодує",
    ["needs.thirst"] = "Спрага",
    ["needs.thirst.fine"] = "Напоєний",
    ["needs.thirst.low"] = "Спраглий",
    ["needs.thirst.critical"] = "Пересохлий",
    ["needs.thirst.empty"] = "Зневоднений",
    ["needs.rest"] = "Відпочинок",
    ["needs.rest.fine"] = "Відпочилий",
    ["needs.rest.low"] = "Втомлений",
    ["needs.rest.critical"] = "Виснажений",
    ["needs.rest.empty"] = "Позбавлений сну",
})
