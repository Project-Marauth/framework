if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["editortext.command.description"] = "Show or hide the notes mappers left in the map.",
    ["editortext.command.name"] = "Map Labels",
    ["editortext.hidden"] = "Map labels hidden.",
    ["editortext.none"] = "This map has no labels.",
    ["editortext.option.distance"] = "Map Label Distance",
    ["editortext.privilege.description"] = "See the notes mappers left in the map.",
    ["editortext.privilege.name"] = "See Map Labels",
    ["editortext.shown"] = "Map labels shown.",
})
