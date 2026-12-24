--- Optional console shortcuts for the live creative workspace.
---@realm client

concommand.Remove("marauth_builder_undo")
concommand.Remove("marauth_builder_export")
concommand.Remove("marauth_builder_transform_reset")
concommand.Remove("marauth_builder_reroll")

concommand.Remove("marauth_builder_panel")

concommand.Add("marauth_world_editor", function()
    if ( marauth.builder.editor.Toggle ) then
        marauth.builder.editor:Toggle()
    end
end)

concommand.Add("marauth_builder_refresh", function()
    marauth.builder:Request(true)
end)

concommand.Add("marauth_builder_redo", function()
    marauth.builder:SendAction("redo")
end)

concommand.Add("marauth_build_mode", function()
    marauth.builder:SendAction("mode", {
        enabled = !marauth.builder:IsBuilding(LocalPlayer()),
    })
end)

concommand.Add("marauth_builder_cancel", function()
    marauth.builder:ClearPreview()
end)
