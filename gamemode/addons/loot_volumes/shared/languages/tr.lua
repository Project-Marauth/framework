if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["lootvolumes.editor.label"] = "Ganimet hacmi",
    ["lootvolumes.field.profile"] = "Ganimet profili",
    ["lootvolumes.field.hitbox.min"] = "Vuruş kutusu minimumu",
    ["lootvolumes.field.hitbox.max"] = "Vuruş kutusu maksimumu",
    ["lootvolumes.name.default"] = "Ganimet Hacmi",
    ["lootvolumes.subtitle.locked"] = "Kilitli",
    ["lootvolumes.subtitle.lootable"] = "Yağmalanabilir",
    ["lootvolumes.subtitle.noprofile"] = "Ganimet profili yok",
    ["lootvolumes.subtitle.searched"] = "Arandı",
    ["lootvolumes.use.forceopen"] = "Zorla aç",
    ["lootvolumes.use.search"] = "Ara",
    ["lootvolumes.validate.limit"] = "Bir ganimet hacminin vuruş kutusu, başlangıç noktasından en fazla {1} birim uzanabilir.",
    ["lootvolumes.validate.order"] = "Bir ganimet hacminin vuruş kutusu minimumu, maksimumundan küçük kalmalıdır.",
    ["lootvolumes.validate.scale"] = "Bir ganimet hacminin vuruş kutusunu ölçeklendirmek yerine yeniden boyutlandırın.",
})
