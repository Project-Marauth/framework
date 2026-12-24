if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["watersources.editor.label"] = "Su kaynağı",
    ["watersources.field.clean"] = "Temiz su",
    ["watersources.field.hitbox.min"] = "Çarpışma kutusu minimumu",
    ["watersources.field.hitbox.max"] = "Çarpışma kutusu maksimumu",
    ["watersources.interaction.drinking"] = "İçiliyor...",
    ["watersources.interaction.filling"] = "Dolduruluyor...",
    ["watersources.refuse.busy"] = "Meşgulsünüz.",
    ["watersources.refuse.fill"] = "Bunu dolduramadınız.",
    ["watersources.refuse.none"] = "Orada su yok.",
    ["watersources.refuse.nothing"] = "Dolduracak bir şeyiniz yok.",
    ["watersources.refuse.now"] = "Bunu şu anda yapamazsınız.",
    ["watersources.refuse.room"] = "Dolu kap için yeriniz yok.",
    ["watersources.use.drink"] = "İç",
    ["watersources.use.drinkdirty"] = "Kirli su iç",
    ["watersources.use.fill"] = "Kabı doldur",
    ["watersources.validate.limit"] = "Bir su kaynağının çarpışma kutusu, başlangıç noktasından en fazla {1} birime ulaşabilir.",
    ["watersources.validate.order"] = "Bir su kaynağının çarpışma kutusu minimumu, maksimumundan küçük kalmalıdır.",
    ["watersources.validate.scale"] = "Bir su kaynağının çarpışma kutusunu ölçeklendirmek yerine yeniden boyutlandırın.",
})
