if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["editortext.command.description"] = "Pokazuje lub ukrywa notatki pozostawione na mapie przez jej twórców.",
    ["editortext.command.name"] = "Etykiety mapy",
    ["editortext.hidden"] = "Etykiety mapy ukryte.",
    ["editortext.none"] = "Ta mapa nie ma etykiet.",
    ["editortext.option.distance"] = "Zasięg etykiet mapy",
    ["editortext.privilege.description"] = "Wyświetlanie notatek pozostawionych na mapie przez jej twórców.",
    ["editortext.privilege.name"] = "Widok etykiet mapy",
    ["editortext.shown"] = "Etykiety mapy widoczne.",
})
