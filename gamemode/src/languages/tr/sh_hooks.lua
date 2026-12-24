if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["hooks.use.door.open"] = "Kapıyı aç",
    ["hooks.use.door.locked"] = "Kapıyı aç (kilitli)",
    ["hooks.nameplate.unknown"] = "Bilinmiyor",
    ["hooks.marker.framework"] = "ÇERÇEVE {1}",
    ["hooks.marker.versions"] = "ÇERÇEVE {1}   ŞEMA {2}",
})
