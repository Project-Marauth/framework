if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["watersources.editor.label"] = "Wasserquelle",
    ["watersources.field.clean"] = "Sauberes Wasser",
    ["watersources.field.hitbox.min"] = "Hitbox-Minimum",
    ["watersources.field.hitbox.max"] = "Hitbox-Maximum",
    ["watersources.interaction.drinking"] = "Trinken...",
    ["watersources.interaction.filling"] = "Füllen...",
    ["watersources.refuse.busy"] = "Du bist beschäftigt.",
    ["watersources.refuse.fill"] = "Das konntest du nicht füllen.",
    ["watersources.refuse.none"] = "Dort gibt es kein Wasser.",
    ["watersources.refuse.nothing"] = "Du hast nichts zum Füllen.",
    ["watersources.refuse.now"] = "Das kannst du gerade nicht tun.",
    ["watersources.refuse.room"] = "Du hast keinen Platz für den gefüllten Behälter.",
    ["watersources.use.drink"] = "Trinken",
    ["watersources.use.drinkdirty"] = "Verschmutztes Wasser trinken",
    ["watersources.use.fill"] = "Behälter füllen",
    ["watersources.validate.limit"] = "Die Hitbox einer Wasserquelle darf höchstens {1} Einheiten von ihrem Ursprung entfernt reichen.",
    ["watersources.validate.order"] = "Das Hitbox-Minimum einer Wasserquelle muss unter dem Maximum bleiben.",
    ["watersources.validate.scale"] = "Ändere die Größe der Hitbox einer Wasserquelle, statt sie zu skalieren.",
})
