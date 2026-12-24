if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["editortext.command.description"] = "Harita yapımcılarının haritaya bıraktığı notları gösterir veya gizler.",
    ["editortext.command.name"] = "Harita Etiketleri",
    ["editortext.hidden"] = "Harita etiketleri gizlendi.",
    ["editortext.none"] = "Bu haritada etiket yok.",
    ["editortext.option.distance"] = "Harita Etiketi Mesafesi",
    ["editortext.privilege.description"] = "Harita yapımcılarının haritaya bıraktığı notları görün.",
    ["editortext.privilege.name"] = "Harita Etiketlerini Gör",
    ["editortext.shown"] = "Harita etiketleri gösteriliyor.",
})
