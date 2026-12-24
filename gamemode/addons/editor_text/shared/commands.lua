--- `/maplabels`. The server checks the privilege and tells the caller's client to switch the labels, which then requests them itself.
---@realm shared

marauth.command:Add("maplabels", {
    displayName = "@editortext.command.name",
    description = "@editortext.command.description",
    category = "@admin.shared.category.observer",
    privilege = MARAUTH_PRIV_EDITOR_TEXT,
    bAllowConsole = false,
    bNoActivity = true,
    OnRun = function(def, caller)
        net.Start("marauth.editorText.toggle")
        net.Send(caller)
    end,
})
