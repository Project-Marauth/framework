if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["settings.title"] = "Settings",
    ["settings.description"] = "Adjust your controls, audio and interface preferences.",
    ["settings.hint.keybind"] = "Click, then press a key, a mouse button or turn the wheel to bind it. Right-click restores the default.",
    ["settings.hint.listening"] = "Press a key, a mouse button or turn the wheel to bind it. Escape or a click elsewhere cancels.",
    ["settings.hint.slider"] = "Drag to adjust. Click the number to type an exact value.",
    ["settings.hint.search"] = "Matches setting names, categories and descriptions; every word has to appear. Escape clears the search.",
    ["settings.count.one"] = "{1} setting",
    ["settings.count.other"] = "{1} settings",
    ["settings.search"] = "Search",
    ["settings.search.placeholder"] = "Search settings",
    ["settings.search.clear"] = "Clear",
    ["settings.search.clear.tip"] = "Clear search",
    ["settings.search.results"] = "Results",
    ["settings.search.showing"] = "Showing {1} of {2}.",
    ["settings.search.empty.title"] = "No matching settings",
    ["settings.search.empty.body"] = "Nothing matches that search. Try another word, or clear the search.",
    ["settings.empty.title"] = "No settings",
    ["settings.empty.body"] = "There is nothing to change here yet. Settings appear once the framework or the server adds some.",
})
