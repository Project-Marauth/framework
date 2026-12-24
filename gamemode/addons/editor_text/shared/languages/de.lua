if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["editortext.command.description"] = "Blendet die Notizen der Mapper in der Karte ein oder aus.",
    ["editortext.command.name"] = "Kartenbeschriftungen",
    ["editortext.hidden"] = "Kartenbeschriftungen ausgeblendet.",
    ["editortext.none"] = "Diese Karte hat keine Beschriftungen.",
    ["editortext.option.distance"] = "Sichtweite der Kartenbeschriftungen",
    ["editortext.privilege.description"] = "Die Notizen der Mapper in der Karte sehen.",
    ["editortext.privilege.name"] = "Kartenbeschriftungen sehen",
    ["editortext.shown"] = "Kartenbeschriftungen eingeblendet.",
})
